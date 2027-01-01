// pilotbots.dll - native side of Pilot Bots, loaded next to the official R1Delta tier0.dll.
//
// The installer adds this DLL to tier0.dll's import table, so Windows loads it before tier0's own
// DllMain runs. Nothing here links against R1Delta: everything goes straight to the game binaries
// (launcher.dll hosts vscript, plus server.dll and engine.dll). R1Delta 5.x switched launcher.dll
// and engine.dll to the Titanfall Online builds (r1delta\bin_tfo) and renamed server.dll to
// server_local.dll; launcher addresses are chosen per build (kLauncherBuilds). Port of
// R1Delta's server/ai/bot_control.cpp, CreateDummyBot, the bot branch of PlayerMoveRunCommand
// and the CL_CopyExistingEntity guard.
//
// Listen server / client only: in the dedicated server (no launcher.dll) the DLL does nothing.
//
// Hook order matters where R1Delta hooks the same function:
// - launcher CreateNewVM: ours must be the INNER hook (R1Delta's returns a fake server VM), so it
//   is installed when engine.dll loads, before R1Delta's hook at server.dll load.
// - server PlayerMoveRunCommand: R1Delta skips all its usercmd hooks if the prologue was changed,
//   so ours must be the OUTER hook, installed after R1Delta's (see InstallLateHooks).

#include <windows.h>
#include <winternl.h>
#include <algorithm>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <functional>
#include <queue>
#include <string>
#include <vector>
#include "MinHook.h"

#pragma comment(lib, "advapi32.lib")

#include "version.h"
#include "compat_fingerprint.h"

//=============================================================================
// Log: pilotbots.log next to this DLL (r1delta\bin_delta). The launcher starts the game with the
// Titanfall install as working directory, so relative paths don't point at the R1Delta folder.
//=============================================================================
static char g_logPath[MAX_PATH];

static void InitLogPath(HMODULE module)
{
	DWORD n = GetModuleFileNameA(module, g_logPath, MAX_PATH);
	char* slash = n ? strrchr(g_logPath, '\\') : nullptr;
	if (slash && (size_t)(slash - g_logPath) + sizeof("\\pilotbots.log") <= MAX_PATH)
		strcpy_s(slash, MAX_PATH - (slash - g_logPath), "\\pilotbots.log");
	else
		strcpy_s(g_logPath, "pilotbots.log");
}

static void Log(const char* fmt, ...)
{
	char buf[1024];
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(buf, sizeof(buf), fmt, ap);
	va_end(ap);
	FILE* f = nullptr;
	if (fopen_s(&f, g_logPath, "a") == 0 && f) {
		SYSTEMTIME t;
		GetLocalTime(&t);
		fprintf(f, "[%02d:%02d:%02d] %s\n", t.wHour, t.wMinute, t.wSecond, buf);
		fclose(f);
	}
}

//=============================================================================
// Game binaries
//=============================================================================
static uintptr_t g_launcher;
static uintptr_t g_engine;
static uintptr_t g_server;

// R1Delta 5.x loads the game DLL as server_local.dll (byte-identical to 2.x's server.dll).
static uintptr_t ServerModule()
{
	HMODULE m = GetModuleHandleA("server_local.dll");
	if (!m)
		m = GetModuleHandleA("server.dll");
	return reinterpret_cast<uintptr_t>(m);
}

static bool Matches(uintptr_t addr, const unsigned char* sig, size_t len)
{
	return memcmp(reinterpret_cast<const void*>(addr), sig, len) == 0;
}

static bool IsJmp(uintptr_t addr)
{
	return *reinterpret_cast<const unsigned char*>(addr) == 0xE9;
}

// launcher.dll (vscript). R1Delta 2.x ran the retail Titanfall launcher.dll; R1Delta 5.x runs the
// Titanfall Online build from r1delta\bin_tfo. Same Squirrel 2.2.3, other addresses, and in the TFO
// build sq_pushinteger/sq_pushfloat take the VM as first argument (no unused leading pointer).
// TFO addresses come from R1Delta 5.1.2's own address table and hook list for that launcher.dll (checked again on 5.1.3: unchanged).
struct LauncherBuild {
	const char* name;
	uintptr_t createNewVM;
	uintptr_t addSquirrelReg;
	uintptr_t sqGetString;
	uintptr_t sqGetInteger;
	uintptr_t sqGetFloat;
	uintptr_t sqGetStackObj;
	uintptr_t sqPushString;
	uintptr_t sqPushInteger;
	uintptr_t sqPushFloat;
	uintptr_t sqNewArray;
	uintptr_t sqArrayAppend;
	uintptr_t sqThrowError;
	uintptr_t serverPrint;		// server VM print function (R1Delta replaces it)
	bool pushTakesVMFirst;		// sq_pushinteger(vm, n) instead of sq_pushinteger(unused, vm, n)
	const unsigned char* sigCreateNewVM; size_t sigCreateNewVMLen;
	const unsigned char* sigPushString; size_t sigPushStringLen;
	const unsigned char* sigPushFloat; size_t sigPushFloatLen;
};

static const unsigned char kSigCreateNewVM[] = { 0x48, 0x89, 0x74, 0x24, 0x10, 0x57, 0x48, 0x83, 0xEC, 0x30 };
static const unsigned char kSigSqPushString[] = { 0x40, 0x56, 0x48, 0x83, 0xEC, 0x20, 0x48, 0x8B, 0xF1 };
static const unsigned char kSigSqPushFloat[] = { 0x48, 0x83, 0xEC, 0x38, 0x8B, 0x4A, 0x50 };
// TFO: CreateVM up to "cmp edx, 2" (the language check), so a generic prologue cannot match.
static const unsigned char kSigCreateNewVMTfo[] = { 0x40, 0x57, 0x48, 0x83, 0xEC, 0x40, 0x48, 0xC7, 0x44, 0x24, 0x20, 0xFE,
	0xFF, 0xFF, 0xFF, 0x48, 0x89, 0x5C, 0x24, 0x50, 0x48, 0x89, 0x6C, 0x24, 0x58, 0x48, 0x89, 0x74, 0x24, 0x60, 0x0F, 0x29,
	0x74, 0x24, 0x30, 0x0F, 0x28, 0xF3, 0x41, 0x8B, 0xF8, 0x33, 0xF6, 0x83, 0xFA, 0x02 };
static const unsigned char kSigSqPushStringTfo[] = { 0x40, 0x57, 0x48, 0x83, 0xEC, 0x30, 0x48, 0xC7, 0x44, 0x24, 0x20, 0xFE,
	0xFF, 0xFF, 0xFF, 0x48 };
static const unsigned char kSigSqPushFloatTfo[] = { 0x48, 0x83, 0xEC, 0x48, 0x48, 0xC7, 0x44, 0x24, 0x20, 0xFE, 0xFF, 0xFF,
	0xFF, 0x48, 0xC7, 0x44 };

static const LauncherBuild kLauncherBuilds[] = {
	{ "retail (R1Delta 2.x)", 0x1210, 0x8E50, 0x16880, 0xE740, 0xE6F0, 0xE7F0, 0x14C30, 0xEA10, 0xE9B0, 0x14FB0, 0x152A0, 0x18930, 0xB640, false,
		kSigCreateNewVM, sizeof(kSigCreateNewVM), kSigSqPushString, sizeof(kSigSqPushString), kSigSqPushFloat, sizeof(kSigSqPushFloat) },
	{ "TFO (R1Delta 5.x)", 0x1C2A0, 0x22900, 0x2D170, 0x28AF0, 0x28AA0, 0x28BA0, 0x2BE30, 0x2BF30, 0x2C000, 0x2C200, 0x2C400, 0x2E720, 0x254F0, true,
		kSigCreateNewVMTfo, sizeof(kSigCreateNewVMTfo), kSigSqPushStringTfo, sizeof(kSigSqPushStringTfo), kSigSqPushFloatTfo, sizeof(kSigSqPushFloatTfo) },
};
static const LauncherBuild* g_lb;

// server.dll (R1Delta 5.x: server_local.dll, same bytes)
static const uintptr_t kGpGlobals = 0xC310C0;		// CServerGameDLL::DLLInit stores pGlobals here
static const uintptr_t kPlayerMoveRunCommand = 0x514F00;
static const uintptr_t kParentToWorldAngles = 0x4E2D20;	// see LocalViewAngles
static const uintptr_t kChangeTeam = 0x554660;		// CPortal_Player::ChangeTeam
static const uintptr_t kClientFullyConnected = 0x1499E0;
static const uintptr_t kEntityConstant = 0xD42040;	// CBaseEntity script class, for entity args
static const uintptr_t kAINetworkManager = 0xC31898;
static const uintptr_t kClampPlayerFrameTimeParent = 0xB5A980;
static const uintptr_t kClampFrameTimeBase = 0xC310F8;
static const uintptr_t kClampFrameTimeOffset = 0xC31100;

// engine.dll. Retail (R1Delta 2.x) and TFO (R1Delta 5.x, r1delta\bin_tfo) builds. The TFO engine
// has no out-of-line ConVar constructor (it is inlined everywhere); see RegisterConVars.
static const uintptr_t kCLCopyExistingEntity = 0x536F0;
static const uintptr_t kHostError = 0x130510;
static const uintptr_t kConVarCtor = 0x481AF0;
static const uintptr_t kCLCopyExistingEntityTfo = 0x81B60;	// same struct offsets (+0x10, +0x28, frame +0x3C)
static const uintptr_t kHostErrorTfo = 0x17ECC0;				// "Host_Error: recursively entered"
static const uintptr_t kEDAllocTfo = 0x1A3810;				// ED_Alloc ("ED_Alloc: no free edicts"), see Hook_EDAlloc...
static const uintptr_t kNumEdictsTfo = 0x2998474;			// ...and the sv.num_edicts, max_edicts and edicts it reads
static const uintptr_t kMaxEdictsTfo = 0x2998478;
static const uintptr_t kEdictsTfo = 0x2998480;
static uintptr_t g_hostError;	// absolute address of the Host_Error of the loaded engine

// Original first bytes (a hook by R1Delta replaces them with a JMP, which is accepted too).
static const unsigned char kSigAddSquirrelReg[] = { 0x48, 0x89, 0x5C, 0x24, 0x08, 0x57, 0x48, 0x83, 0xEC, 0x20 };	// same in both launcher builds
static const unsigned char kSigRunCommand[] = { 0x48, 0x8B, 0xC4, 0x48, 0x89, 0x58, 0x08, 0x48, 0x89, 0x70, 0x10, 0x48 };
static const unsigned char kSigParentToWorldAngles[] = { 0x4C, 0x8B, 0xDC, 0x49, 0x89, 0x5B, 0x08, 0x49, 0x89, 0x73, 0x10, 0x57, 0x48, 0x81, 0xEC, 0xC0 };
static const unsigned char kSigChangeTeam[] = { 0x48, 0x89, 0x5C, 0x24, 0x10, 0x48, 0x89, 0x6C, 0x24, 0x18, 0x57, 0x48 };
static const unsigned char kSigClientFullyConnected[] = { 0x40, 0x53, 0x48, 0x83, 0xEC, 0x20, 0xF6, 0x02, 0x04 };
static const unsigned char kSigCLCopyExistingEntity[] = { 0x40, 0x53, 0x55, 0x57, 0x41, 0x55, 0x41, 0x56, 0x48, 0x83, 0xEC, 0x70 };
static const unsigned char kSigCLCopyExistingEntityTfo[] = { 0x40, 0x55, 0x56, 0x41, 0x54, 0x41, 0x56, 0x48, 0x83, 0xEC, 0x78, 0x4C, 0x8B, 0x49, 0x38 };
// Up to where it has read sv.num_edicts and sv.edicts, relative addresses included: a match also proves kNumEdictsTfo and kEdictsTfo.
static const unsigned char kSigEDAllocTfo[] = { 0x40, 0x53, 0xB8, 0x20, 0x10, 0x00, 0x00, 0xE8, 0xD4, 0x98, 0x2F, 0x00, 0x48, 0x2B, 0xE0,
	0x85, 0xC9, 0x78, 0x3E, 0x3B, 0x0D, 0x4B, 0x4C, 0x7F, 0x02, 0x7C, 0x0B, 0x33, 0xC0, 0x48, 0x81, 0xC4, 0x20, 0x10, 0x00, 0x00, 0x5B,
	0xC3, 0x48, 0x63, 0xC1, 0x48, 0x6B, 0xD8, 0x38, 0x48, 0x03, 0x1D, 0x3C, 0x4C, 0x7F, 0x02 };
constexpr size_t kEDAllocBody = 0x13;	// where the first of those reads starts, past what a hook replaces
static const unsigned char kSigHostError[] = { 0x48, 0x89, 0x4C, 0x24, 0x08, 0x48, 0x89, 0x54, 0x24, 0x10 };
static const unsigned char kSigConVarCtor[] = { 0x48, 0x89, 0x5C, 0x24, 0x08, 0x48, 0x89, 0x6C, 0x24, 0x10 };
static const unsigned char kSigServerPrint[] = { 0x48, 0x8B, 0xC4, 0x48, 0x89, 0x50, 0x10, 0x4C, 0x89, 0x40, 0x18 };	// same in both launcher builds

#define SIG_OK(base, off, sig) Matches((base) + (off), sig, sizeof(sig))
#define SIG_OR_JMP(base, off, sig) (SIG_OK(base, off, sig) || IsJmp((base) + (off)))

//=============================================================================
// Squirrel API (launcher.dll). The R1SquirrelVM* first argument of some calls is unused.
//=============================================================================
typedef long SQInteger;
typedef SQInteger SQRESULT;
typedef float SQFloat;
typedef struct SQVM* HSQUIRRELVM;
typedef SQInteger (*SQFUNCTION)(HSQUIRRELVM);
#define SQ_FAILED(r) ((r) < 0)

struct SQObject {
	unsigned int type;
	unsigned int pad;
	void* value;
};

static SQRESULT (*sq_getstring)(HSQUIRRELVM, SQInteger, const char**);
static SQRESULT (*sq_getinteger)(void*, HSQUIRRELVM, SQInteger, SQInteger*);
static SQRESULT (*sq_getfloat)(void*, HSQUIRRELVM, SQInteger, SQFloat*);
static SQRESULT (*sq_getstackobj)(void*, HSQUIRRELVM, SQInteger, SQObject*);
static void (*sq_pushstring)(HSQUIRRELVM, const char*, SQInteger);
static void (*sq_pushinteger_r1)(void*, HSQUIRRELVM, SQInteger);	// retail launcher
static void (*sq_pushfloat_r1)(void*, HSQUIRRELVM, SQFloat);
static void (*sq_pushinteger_tfo)(HSQUIRRELVM, SQInteger);			// TFO launcher
static void (*sq_pushfloat_tfo)(HSQUIRRELVM, SQFloat);
static void (*sq_newarray)(HSQUIRRELVM, SQInteger);
static SQRESULT (*sq_arrayappend)(HSQUIRRELVM, SQInteger);
static SQRESULT (*sq_throwerror)(HSQUIRRELVM, const char*);

static void PushInteger(HSQUIRRELVM v, SQInteger n)
{
	if (sq_pushinteger_tfo)
		sq_pushinteger_tfo(v, n);
	else
		sq_pushinteger_r1(nullptr, v, n);
}

static void PushFloat(HSQUIRRELVM v, SQFloat f)
{
	if (sq_pushfloat_tfo)
		sq_pushfloat_tfo(v, f);
	else
		sq_pushfloat_r1(nullptr, v, f);
}

// Same layout R1Delta uses (squirrel.h, SQFuncRegistrationInternal).
struct SQFuncReg {
	const char* squirrelFuncName;
	const char* cppFuncName;
	const char* helpText;
	const char* szTypeMask;
	__int64 nparamscheck;
	const char* returnValueTypeText;
	const char* argNamesText;
	__int64 unk32;
	char pad[0x20];
	void* pfnBinding;
	void* pFunction;
	__int64 flags;
};
static_assert(sizeof(SQFuncReg) == 0x78, "SQFuncReg layout");

typedef __int64 (*AddSquirrelReg_t)(void* vm, SQFuncReg* reg);
static AddSquirrelReg_t g_addSquirrelReg;

static __int64 __fastcall SQFuncBindingFn(__int64(__fastcall* a1)(const char*), __int64, const char** a3, __int64, __int64 a5)
{
	static const char* empty = "";
	__int64 result = a1(*a3 ? *a3 : empty);
	*(unsigned short*)(a5 + 8) = 32;
	*(__int64*)a5 = result;
	return result;
}

// Entity argument: same as R1Delta's CSquirrelVM__GetEntityFromInstance_Rebuild.
static void* GetEntityArg(HSQUIRRELVM v, SQInteger index)
{
	SQObject obj = {};
	if (SQ_FAILED(sq_getstackobj(nullptr, v, index, &obj)))
		return nullptr;
	if (obj.type != 0xA008000 || !obj.value)	// OT_INSTANCE
		return nullptr;
	const uintptr_t inst = reinterpret_cast<uintptr_t>(obj.value);
	const uintptr_t ctx = *reinterpret_cast<uintptr_t*>(inst + 64);
	if (!ctx)
		return nullptr;
	const uintptr_t wanted = g_server + kEntityConstant;
	const uintptr_t cls = *reinterpret_cast<uintptr_t*>(*reinterpret_cast<uintptr_t*>(inst + 56) + 128);
	if (cls != wanted) {
		if (cls < 2)
			return nullptr;
		uintptr_t base = *reinterpret_cast<uintptr_t*>(cls + 24);
		while (base && base != wanted)
			base = *reinterpret_cast<uintptr_t*>(base + 24);
		if (!base)
			return nullptr;
	}
	return *reinterpret_cast<void**>(ctx);
}

static bool GetFloatArg(HSQUIRRELVM v, SQInteger index, float& out)
{
	SQFloat value = 0.0f;
	if (SQ_FAILED(sq_getfloat(nullptr, v, index, &value)))
		return false;
	out = value;
	return true;
}

static bool GetIntArg(HSQUIRRELVM v, SQInteger index, int& out)
{
	SQInteger value = 0;
	if (SQ_FAILED(sq_getinteger(nullptr, v, index, &value)))
		return false;
	out = static_cast<int>(value);
	return true;
}

static void PushFloatArray(HSQUIRRELVM v, const std::vector<float>& values)
{
	sq_newarray(v, 0);
	for (float value : values) {
		PushFloat(v, value);
		sq_arrayappend(v, -2);
	}
}

//=============================================================================
// Server globals and players
//=============================================================================
struct CGlobalVars {
	char pad0[0x28];
	float interval_per_tick;	// 0x28
	char pad1[0x78 - 0x2C];
	void* pEdicts;				// 0x78
};

static CGlobalVars* Globals()
{
	return g_server ? *reinterpret_cast<CGlobalVars**>(g_server + kGpGlobals) : nullptr;
}

constexpr int kMaxBotSlots = 128;
constexpr size_t kPlayerEdictOffset = 64;
constexpr size_t kEdictSize = 56;
constexpr size_t kPlayerFlagsOffset = 0x168;
constexpr unsigned int kFlAtControls = 0x40;
constexpr unsigned int kFlFakeClient = 0x100;
constexpr size_t kPlayerAccumulatedFrameTime = 7036;
constexpr size_t kPlayerFrameTimeReference = 7040;
constexpr size_t kPlayerPaused = 7052;

static int GetPlayerSlot(uintptr_t player)
{
	CGlobalVars* globals = Globals();
	if (!player || !globals || !globals->pEdicts)
		return -1;
	const __int64 edict = *reinterpret_cast<__int64*>(player + kPlayerEdictOffset);
	const __int64 index = (edict - reinterpret_cast<__int64>(globals->pEdicts)) / static_cast<__int64>(kEdictSize);
	if (index < 0 || index >= kMaxBotSlots)
		return -1;
	return static_cast<int>(index);
}

constexpr size_t kEntityParent = 0x1C8;	// handle of what it is attached to, -1 for nothing

static bool IsFakeClient(uintptr_t player)
{
	return (*reinterpret_cast<unsigned int*>(player + kPlayerFlagsOffset) & kFlFakeClient) != 0;
}

//=============================================================================
// Bot input (BotSetInput/BotPressButtons -> written into the bot's usercmd)
//=============================================================================
namespace BotUserCmd {
	constexpr size_t kWorldViewAngles = 0x0C;
	constexpr size_t kUseLocalViewAngles = 0x18;	// byte
	constexpr size_t kLocalViewAngles = 0x1C;
	constexpr size_t kForwardMove = 52;
	constexpr size_t kSideMove = 56;
	constexpr size_t kUpMove = 60;
	constexpr size_t kButtons = 64;
	constexpr size_t kFrameTime = 160;
}

namespace BotButtons {
	constexpr int kForward = 0x8;
	constexpr int kBack = 0x10;
	constexpr int kMoveLeft = 0x200;
	constexpr int kMoveRight = 0x400;
}

struct BotInput {
	float forward = 0.0f;
	float side = 0.0f;
	float up = 0.0f;
	float pitch = 0.0f;
	float yaw = 0.0f;
	int heldButtons = 0;
	int pulseButtons = 0;	// applied to exactly one usercmd, so jump/melee get a fresh press edge
	bool active = false;
};

struct BotCmdStats {
	unsigned int seen = 0;
	unsigned int applied = 0;
	float lastForward = 0.0f;
	int lastButtons = 0;
	float lastFrameTime = 0.0f;
	float effFrameTimeBefore = 0.0f;
	float effFrameTime = 0.0f;
	unsigned int clampFixes = 0;
	unsigned int playerFlags = 0;
	int paused = 0;
	float accumulated = 0.0f;
	float reference = 0.0f;
};

static BotInput s_botInputs[kMaxBotSlots];
static BotCmdStats s_botCmdStats[kMaxBotSlots];

static BotInput* GetBotInputArg(HSQUIRRELVM v)
{
	const int slot = GetPlayerSlot(reinterpret_cast<uintptr_t>(GetEntityArg(v, 2)));
	return slot < 0 ? nullptr : &s_botInputs[slot];
}

static void WriteVector(uintptr_t address, float x, float y, float z)
{
	auto* vec = reinterpret_cast<float*>(address);
	vec[0] = x;
	vec[1] = y;
	vec[2] = z;
}

// Angles <-> rotation matrix, as the engine has them (pitch, yaw, roll in degrees; columns forward, left, up).
static void AnglesToMatrix(const float* angles, float m[3][3])
{
	constexpr float kRad = 3.14159265358979f / 180.0f;
	const float sp = std::sin(angles[0] * kRad), cp = std::cos(angles[0] * kRad);
	const float sy = std::sin(angles[1] * kRad), cy = std::cos(angles[1] * kRad);
	const float sr = std::sin(angles[2] * kRad), cr = std::cos(angles[2] * kRad);
	m[0][0] = cp * cy; m[0][1] = sr * sp * cy - cr * sy; m[0][2] = cr * sp * cy + sr * sy;
	m[1][0] = cp * sy; m[1][1] = sr * sp * sy + cr * cy; m[1][2] = cr * sp * sy - sr * cy;
	m[2][0] = -sp;     m[2][1] = sr * cp;                m[2][2] = cr * cp;
}

// World view angles as seen from a parent turned by parentAngles.
static void WorldToLocalAngles(const float* parentAngles, const float* world, float* local)
{
	constexpr float kDeg = 180.0f / 3.14159265358979f;
	float p[3][3], w[3][3], l[3][3];
	AnglesToMatrix(parentAngles, p);
	AnglesToMatrix(world, w);
	for (int i = 0; i < 3; ++i)
		for (int j = 0; j < 3; ++j)
			l[i][j] = p[0][i] * w[0][j] + p[1][i] * w[1][j] + p[2][i] * w[2][j];
	const float flat = std::sqrt(l[0][0] * l[0][0] + l[1][0] * l[1][0]);
	local[0] = std::atan2(-l[2][0], flat) * kDeg;
	local[1] = flat > 0.001f ? std::atan2(l[1][0], l[0][0]) * kDeg : std::atan2(-l[0][1], l[1][1]) * kDeg;
	local[2] = flat > 0.001f ? std::atan2(l[2][1], l[2][2]) * kDeg : 0.0f;
}

// A player attached to something (an execution, a rodeo, a dropship) keeps his view relative to it, and his client
// sends it that way, with a byte that says so. Without the byte the server turns the command's world angles by the
// parent, stores that as the relative view, and turns it by the parent again to get the eyes: a bot that looked at
// its execution's victim (-101 degrees) ended up at 58, with the kill replay's camera facing away.
// kParentToWorldAngles turns angles by the parent; from zero angles it gives the parent's own.
static bool LocalViewAngles(uintptr_t player, const float* world, float* local)
{
	typedef float* (__fastcall* ParentToWorldAngles_t)(uintptr_t, float*, const float*);
	static const bool known = SIG_OK(g_server, kParentToWorldAngles, kSigParentToWorldAngles);
	if (!known || *reinterpret_cast<const int*>(player + kEntityParent) == -1)
		return false;
	const float zero[3] = {};
	float parent[3] = {};
	reinterpret_cast<ParentToWorldAngles_t>(g_server + kParentToWorldAngles)(player, parent, zero);
	WorldToLocalAngles(parent, world, local);
	return true;
}

static void ApplyToUserCmd(uintptr_t player, uintptr_t userCmd)
{
	const int slot = GetPlayerSlot(player);
	if (slot < 0)
		return;

	BotCmdStats& stats = s_botCmdStats[slot];
	++stats.seen;
	stats.lastFrameTime = *reinterpret_cast<const float*>(userCmd + BotUserCmd::kFrameTime);

	BotInput& input = s_botInputs[slot];
	if (!input.active)
		return;
	++stats.applied;

	// Bots are left with FL_ATCONTROLS after the match intro (humans get it cleared per player),
	// and CPlayerMove::SetupMove drops forward/side/up while it is set.
	*reinterpret_cast<unsigned int*>(player + kPlayerFlagsOffset) &= ~kFlAtControls;
	stats.lastForward = input.forward;

	int buttons = input.heldButtons | input.pulseButtons;
	input.pulseButtons = 0;
	if (input.forward > 0.0f)
		buttons |= BotButtons::kForward;
	else if (input.forward < 0.0f)
		buttons |= BotButtons::kBack;
	if (input.side > 0.0f)
		buttons |= BotButtons::kMoveRight;
	else if (input.side < 0.0f)
		buttons |= BotButtons::kMoveLeft;

	WriteVector(userCmd + BotUserCmd::kWorldViewAngles, input.pitch, input.yaw, 0.0f);
	const float world[3] = { input.pitch, input.yaw, 0.0f };
	float local[3] = { input.pitch, input.yaw, 0.0f };
	const bool attached = LocalViewAngles(player, world, local);
	*reinterpret_cast<unsigned char*>(userCmd + BotUserCmd::kUseLocalViewAngles) = attached ? 1 : 0;
	WriteVector(userCmd + BotUserCmd::kLocalViewAngles, local[0], local[1], local[2]);
	*reinterpret_cast<float*>(userCmd + BotUserCmd::kForwardMove) = input.forward;
	*reinterpret_cast<float*>(userCmd + BotUserCmd::kSideMove) = input.side;
	*reinterpret_cast<float*>(userCmd + BotUserCmd::kUpMove) = input.up;
	*reinterpret_cast<int*>(userCmd + BotUserCmd::kButtons) = buttons;
	stats.lastButtons = buttons;
}

// Movement frame time retail RunCommand will use for a non-paused player (0 = the command can't
// move). Same as R1Delta's GetEffectiveUserCmdFrameTime without the paused/noclip branch.
static float EffectiveFrameTime(uintptr_t player, uintptr_t userCmd, float intervalPerTick)
{
	float frameTime = intervalPerTick;
	const float commandFrameTime = *reinterpret_cast<float*>(userCmd + BotUserCmd::kFrameTime);
	if (commandFrameTime != 0.0f)
		frameTime = commandFrameTime;

	const uintptr_t clampParent = *reinterpret_cast<uintptr_t*>(g_server + kClampPlayerFrameTimeParent);
	if (clampParent && *reinterpret_cast<int*>(clampParent + 0x64) != 0) {
		const float baseTime = *reinterpret_cast<float*>(g_server + kClampFrameTimeBase);
		float slack = (baseTime - *reinterpret_cast<float*>(player + kPlayerFrameTimeReference)) * 0.016669999808073044f;
		slack = std::fmin(std::fmax(slack, 3.0f), 10.0f);
		const float limit = *reinterpret_cast<float*>(g_server + kClampFrameTimeOffset) + baseTime + slack;
		const float accumulated = *reinterpret_cast<float*>(player + kPlayerAccumulatedFrameTime);
		if (!(limit >= accumulated))
			frameTime = 0.0f;
	}
	return frameTime;
}

typedef __int64 (__fastcall* RunCommand_t)(uintptr_t, uintptr_t, uintptr_t, uintptr_t);
static RunCommand_t g_runCommandOriginal;

static __int64 __fastcall Hook_PlayerMoveRunCommand(uintptr_t playerMove, uintptr_t player, uintptr_t userCmd, uintptr_t moveHelper)
{
	CGlobalVars* globals = Globals();
	if (!player || !userCmd || !globals || !IsFakeClient(player))
		return g_runCommandOriginal(playerMove, player, userCmd, moveHelper);

	ApplyToUserCmd(player, userCmd);

	// Bots get their commands from the server itself, so their accumulated command time can run
	// ahead of the frame time clamp's clock and every command ends up with zero movement time.
	// Pull it back to the clamp clock so the command moves.
	const bool paused = *reinterpret_cast<unsigned char*>(player + kPlayerPaused) != 0;
	const float before = paused ? 0.0f : EffectiveFrameTime(player, userCmd, globals->interval_per_tick);
	float after = before;
	if (before == 0.0f && !paused) {
		const float baseTime = *reinterpret_cast<float*>(g_server + kClampFrameTimeBase);
		float& accumulated = *reinterpret_cast<float*>(player + kPlayerAccumulatedFrameTime);
		if (accumulated > baseTime)
			accumulated = baseTime;
		after = EffectiveFrameTime(player, userCmd, globals->interval_per_tick);
	}

	const int slot = GetPlayerSlot(player);
	if (slot >= 0) {
		BotCmdStats& stats = s_botCmdStats[slot];
		stats.effFrameTimeBefore = before;
		stats.effFrameTime = after;
		if (before == 0.0f)
			++stats.clampFixes;
		stats.playerFlags = *reinterpret_cast<unsigned int*>(player + kPlayerFlagsOffset);
		stats.paused = paused;
		stats.accumulated = *reinterpret_cast<float*>(player + kPlayerAccumulatedFrameTime);
		stats.reference = *reinterpret_cast<float*>(player + kPlayerFrameTimeReference);
	}
	return g_runCommandOriginal(playerMove, player, userCmd, moveHelper);
}

//=============================================================================
// Bot creation
//=============================================================================
class CPluginBotManager {
public:
	virtual void* GetBotController(uint16_t* pEdict);
	virtual __int64 CreateBot(const char* botname);
};

static bool s_creatingBot;
static int s_botTeam;
static int s_botCounter = 1;

typedef __int64 (__fastcall* ChangeTeam_t)(__int64, unsigned int);
static ChangeTeam_t g_changeTeamOriginal;

static __int64 __fastcall Hook_ChangeTeam(__int64 thisptr, unsigned int index)
{
	if (s_creatingBot)
		index = s_botTeam;
	return g_changeTeamOriginal(thisptr, index);
}

static bool CreateBot(int team, const char* name, char* outName, size_t outNameSize)
{
	if (!g_changeTeamOriginal) {
		Log("CreateBot: ChangeTeam hook not installed");
		return false;	// without the team hook the bot would join the wrong team
	}

	char botName[32];
	if (name && name[0])
		snprintf(botName, sizeof(botName), "%s", name);
	else
		snprintf(botName, sizeof(botName), "Bot%02d", s_botCounter);

	typedef CPluginBotManager* (*CreateInterfaceFn)(const char*, int*);
	auto createInterface = reinterpret_cast<CreateInterfaceFn>(
		GetProcAddress(reinterpret_cast<HMODULE>(g_server), "CreateInterface"));
	if (!createInterface) {
		Log("CreateBot: server CreateInterface not found");
		return false;
	}
	int rc = 0;
	CPluginBotManager* manager = createInterface("BotManager001", &rc);
	if (!manager) {
		Log("CreateBot: BotManager001 not available (rc %d)", rc);
		return false;
	}

	s_botTeam = team;
	s_creatingBot = true;
	__int64 bot = manager->CreateBot(botName);
	s_creatingBot = false;
	if (!bot) {
		Log("CreateBot('%s', team %d) failed: the engine gave no client (no free slot?)", botName, team);
		return false;
	}
	s_botCounter++;

	typedef void (*ClientFullyConnectedFn)(__int64, __int64);
	reinterpret_cast<ClientFullyConnectedFn>(g_server + kClientFullyConnected)(0, bot);
	if (outName && outNameSize)
		snprintf(outName, outNameSize, "%s", botName);
	return true;
}

//=============================================================================
// Navigation (A* over the loaded CAI_Network)
//=============================================================================
constexpr int MAX_HULLS = 5;
constexpr size_t kManagerNetworkOffset = 1600;
constexpr unsigned char kWalkableLinkMask = 0x61;	// same mask the AIN builder uses for traversable links
constexpr unsigned char kWalkLinkBit = 0x01;

#pragma pack(push, 1)
struct CAI_NodeLink {
	short srcId;
	short destId;
	uint8_t hulls[MAX_HULLS];
	char unk0;
	char unk1;
	char unk2[5];
	int64_t flags;
};
struct Vector3f {
	float x, y, z;
};
struct CAI_Node {
	int index;
	Vector3f position;
	float hulls[5];
	float yaw;
	int unk0;
	int flags;
	int unk2[5];
	char unk3[5];
	char pad[3];
	float unk4[5];
	CAI_NodeLink** links;
	char unk5[16];
	int linkcount;
	int unk11;
	short unk6;
	char unk7[16];
	short unk8;
	char unk9[8];
	char scriptdata[8];
};
struct CAI_NetworkHullBitVec {
	uint16_t size;
	uint16_t numInts;
	uint32_t inlineData;
	uint32_t* pData;
};
struct CAI_Network {
	char unk0[8];
	int linkcount;
	int unk1;
	CAI_NetworkHullBitVec hullZoneBits[MAX_HULLS];
	int zonecount[MAX_HULLS];
	int scriptVersion;
	int nodecount;
	int unk5_fake;
	CAI_Node** nodes;
};
#pragma pack(pop)
static_assert(offsetof(CAI_Node, links) == 96, "CAI_Node layout");
static_assert(offsetof(CAI_Node, linkcount) == 120, "CAI_Node layout");
static_assert(offsetof(CAI_Node, scriptdata) == 156, "CAI_Node layout");
static_assert(offsetof(CAI_Network, nodecount) == 120, "CAI_Network layout");
static_assert(offsetof(CAI_Network, nodes) == 128, "CAI_Network layout");

static CAI_Network* GetAINetwork()
{
	if (!g_server)
		return nullptr;
	const uintptr_t manager = *reinterpret_cast<uintptr_t*>(g_server + kAINetworkManager);
	if (!manager)
		return nullptr;
	CAI_Network* network = *reinterpret_cast<CAI_Network**>(manager + kManagerNetworkOffset);
	if (!network || !network->nodes || network->nodecount <= 0)
		return nullptr;
	return network;
}

static float DistanceSquared(const Vector3f& a, const Vector3f& b)
{
	const float dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
	return dx * dx + dy * dy + dz * dz;
}

static int FindNearestNode(const CAI_Network* network, const Vector3f& origin)
{
	int best = -1;
	float bestDistance = 3.402823466e+38F;
	for (int i = 0; i < network->nodecount; ++i) {
		const CAI_Node* node = network->nodes[i];
		if (!node)
			continue;
		const float distance = DistanceSquared(node->position, origin);
		if (distance < bestDistance) {
			bestDistance = distance;
			best = i;
		}
	}
	return best;
}

// Links that are only NPC traverses (0x20/0x40 without the walk bit 0x01): vaults, jump-ups,
// jump-downs, wall climbs and long jumps played as animations by grunts/spectres. A pilot can only
// repeat some of them, so when limits are active a traverse link is usable only up to maxRise of
// climb and maxGap of horizontal distance (going down is always fine), and costs more than walking.
struct TraverseLimits {
	bool active = false;
	float maxRise = 0.0f;
	float maxGap = 0.0f;
	float costScale = 2.0f;
};

static bool TraverseLinkAllowed(const CAI_NodeLink* link, int hull, const Vector3f& from, const Vector3f& to,
	const TraverseLimits& limits, float& costScale)
{
	costScale = 1.0f;
	if (!limits.active || (link->hulls[hull] & kWalkLinkBit) != 0)
		return true;
	const float rise = to.z - from.z;
	const float dx = to.x - from.x, dy = to.y - from.y;
	const float gap = std::sqrt(dx * dx + dy * dy);
	if (rise > limits.maxRise || gap > limits.maxGap)
		return false;
	costScale = limits.costScale;
	return true;
}

static std::vector<int> FindPathNodes(const CAI_Network* network, int startNode, int goalNode, int hull, const TraverseLimits& limits)
{
	std::vector<int> path;
	const int nodeCount = network->nodecount;
	if (startNode < 0 || goalNode < 0 || startNode >= nodeCount || goalNode >= nodeCount)
		return path;

	std::vector<float> gScore(nodeCount, 3.402823466e+38F);
	std::vector<int> cameFrom(nodeCount, -1);
	std::vector<bool> closed(nodeCount, false);
	using QueueEntry = std::pair<float, int>;
	std::priority_queue<QueueEntry, std::vector<QueueEntry>, std::greater<QueueEntry>> open;

	const Vector3f goalPosition = network->nodes[goalNode]->position;
	gScore[startNode] = 0.0f;
	open.push({ std::sqrt(DistanceSquared(network->nodes[startNode]->position, goalPosition)), startNode });

	while (!open.empty()) {
		const int current = open.top().second;
		open.pop();
		if (closed[current])
			continue;
		if (current == goalNode)
			break;
		closed[current] = true;

		const CAI_Node* node = network->nodes[current];
		if (!node || !node->links)
			continue;
		for (int i = 0; i < node->linkcount; ++i) {
			const CAI_NodeLink* link = node->links[i];
			if (!link || (link->hulls[hull] & kWalkableLinkMask) == 0)
				continue;
			const int neighbor = (link->srcId == current) ? link->destId : link->srcId;
			if (neighbor < 0 || neighbor >= nodeCount || closed[neighbor] || !network->nodes[neighbor])
				continue;
			const Vector3f& neighborPosition = network->nodes[neighbor]->position;
			float costScale = 1.0f;
			if (!TraverseLinkAllowed(link, hull, node->position, neighborPosition, limits, costScale))
				continue;
			const float tentative = gScore[current] + costScale * std::sqrt(DistanceSquared(node->position, neighborPosition));
			if (tentative >= gScore[neighbor])
				continue;
			gScore[neighbor] = tentative;
			cameFrom[neighbor] = current;
			open.push({ tentative + std::sqrt(DistanceSquared(neighborPosition, goalPosition)), neighbor });
		}
	}

	if (startNode != goalNode && cameFrom[goalNode] == -1)
		return path;
	for (int node = goalNode; node != -1; node = cameFrom[node])
		path.push_back(node);
	std::reverse(path.begin(), path.end());
	return path;
}

// A* from the node nearest start to the node nearest goal, pushed as a flat [x0, y0, z0, x1, ...]
// array (empty when no path exists).
static void PushPath(HSQUIRRELVM v, const Vector3f& start, const Vector3f& goal, int hull, const TraverseLimits& limits)
{
	std::vector<float> flat;
	const CAI_Network* network = GetAINetwork();
	if (network) {
		const std::vector<int> nodes = FindPathNodes(network, FindNearestNode(network, start), FindNearestNode(network, goal), hull, limits);
		flat.reserve(nodes.size() * 3);
		for (int nodeIndex : nodes) {
			const Vector3f& p = network->nodes[nodeIndex]->position;
			flat.push_back(p.x);
			flat.push_back(p.y);
			flat.push_back(p.z);
		}
	}
	PushFloatArray(v, flat);
}

//=============================================================================
// Script functions
//=============================================================================
static bool s_lateHooksOk;

static SQInteger Script_PilotBotsPing(HSQUIRRELVM v)
{
	char msg[160];
	snprintf(msg, sizeof(msg), "pilotbots.dll %s - hooks %s", PILOTBOTS_VERSION, s_lateHooksOk ? "ok" : "FALHARAM");
	sq_pushstring(v, msg, -1);
	return 1;
}

// Script-side progress and errors go to pilotbots.log too, since the game writes no console log.
static SQInteger Script_PilotBotsLog(HSQUIRRELVM v)
{
	const char* text = nullptr;
	if (SQ_FAILED(sq_getstring(v, 2, &text)) || !text)
		return sq_throwerror(v, "text must be a string");
	Log("script: %s", text);
	return 0;
}

//=============================================================================
// Banners: the server VM hands a styled announcement to the client VM of the same process (the host's
// game), which shows it with the game's own announcement HUD (autorun/cl_pilotbots_captain.nut). Remote
// functions can't be registered by a mod (they are numbered while _remote_functions.nut loads), so the
// text goes through this DLL instead. A short queue: every post gets the next sequence number, and the
// client asks for everything after the last number it saw. Locked: the two VMs may think on different threads.
//=============================================================================
struct Banner { int seq; std::string text; };
static std::vector<Banner> g_banners;
static int g_bannerSeq;
static SRWLOCK g_bannerLock = SRWLOCK_INIT;
static const size_t kBannerKeep = 8;
static const size_t kBannerMaxText = 1024;

// PilotBotsBannerPost( text ) (server VM): queue a banner. Returns its sequence number.
static SQInteger Script_PilotBotsBannerPost(HSQUIRRELVM v)
{
	const char* text = nullptr;
	if (SQ_FAILED(sq_getstring(v, 2, &text)) || !text)
		return sq_throwerror(v, "text must be a string");
	AcquireSRWLockExclusive(&g_bannerLock);
	Banner b;
	b.seq = ++g_bannerSeq;
	b.text.assign(text, strnlen(text, kBannerMaxText));
	g_banners.push_back(b);
	if (g_banners.size() > kBannerKeep)
		g_banners.erase(g_banners.begin());
	int seq = b.seq;
	ReleaseSRWLockExclusive(&g_bannerLock);
	PushInteger(v, seq);
	return 1;
}

// PilotBotsBannerPoll( lastSeq ) (client VM): "" when nothing is newer than lastSeq, else the newer banners,
// each "<seq>\x1e<text>", separated by "\x1d" (characters the texts never contain).
static SQInteger Script_PilotBotsBannerPoll(HSQUIRRELVM v)
{
	int last = 0;
	if (!GetIntArg(v, 2, last))
		return sq_throwerror(v, "lastSeq must be an integer");
	std::string out;
	AcquireSRWLockShared(&g_bannerLock);
	for (const Banner& b : g_banners) {
		if (b.seq <= last)
			continue;
		if (!out.empty())
			out += '\x1d';
		out += std::to_string(b.seq);
		out += '\x1e';
		out += b.text;
	}
	ReleaseSRWLockShared(&g_bannerLock);
	sq_pushstring(v, out.c_str(), (SQInteger)out.size());
	return 1;
}

//=============================================================================
// Learning data: small text files the bot scripts keep between matches (what the bots learned about the
// maps and the players). They live in %LOCALAPPDATA%\PilotBots\learning, outside the R1Delta client folder,
// which the launcher replaces on every update, and outside the mod's own files, so updating or reinstalling
// Pilot Bots keeps them. Names are limited to [a-z0-9_.-] (no paths); each file is capped at kDataMaxSize.
//=============================================================================
static const size_t kDataMaxSize = 1024 * 1024;

static bool DataPath(const char* name, std::wstring& path)
{
	size_t len = strlen(name);
	if (len == 0 || len > 64 || name[0] == '.')
		return false;
	for (size_t i = 0; i < len; i++) {
		char c = name[i];
		if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-' || c == '.'))
			return false;
	}
	wchar_t base[MAX_PATH];
	DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", base, MAX_PATH);
	if (n == 0 || n >= MAX_PATH)
		return false;
	path = base;
	path += L"\\PilotBots";
	CreateDirectoryW(path.c_str(), nullptr);
	path += L"\\learning";
	CreateDirectoryW(path.c_str(), nullptr);
	path += L"\\";
	for (size_t i = 0; i < len; i++)
		path += (wchar_t)name[i];
	path += L".txt";
	return true;
}

// PilotBotsDataLoad( name ): the file's text, or an empty string if there is none (or it can't be read).
static SQInteger Script_PilotBotsDataLoad(HSQUIRRELVM v)
{
	const char* name = nullptr;
	if (SQ_FAILED(sq_getstring(v, 2, &name)) || !name)
		return sq_throwerror(v, "name must be a string");
	std::wstring path;
	if (!DataPath(name, path))
		return sq_throwerror(v, "invalid data name (use a-z, 0-9, _ - .)");

	std::string text;
	HANDLE f = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (f != INVALID_HANDLE_VALUE) {
		LARGE_INTEGER size;
		if (GetFileSizeEx(f, &size) && size.QuadPart > 0 && (size_t)size.QuadPart <= kDataMaxSize) {
			text.resize((size_t)size.QuadPart);
			DWORD read = 0;
			if (!ReadFile(f, &text[0], (DWORD)text.size(), &read, nullptr) || read != text.size())
				text.clear();
		}
		else if (size.QuadPart > (LONGLONG)kDataMaxSize)
			Log("PilotBotsDataLoad(%s): file over %u bytes, ignored", name, (unsigned)kDataMaxSize);
		CloseHandle(f);
	}
	// (A NUL would cut the string short in the script; the scripts never write one.)
	text.resize(strlen(text.c_str()));
	sq_pushstring(v, text.c_str(), (SQInteger)text.size());
	return 1;
}

// PilotBotsDataSave( name, text ): writes the file whole (to a temporary file first, then swapped in, so a
// crash mid-write leaves the previous version). Returns 1 on success, 0 on failure (logged).
static SQInteger Script_PilotBotsDataSave(HSQUIRRELVM v)
{
	const char* name = nullptr;
	const char* text = nullptr;
	if (SQ_FAILED(sq_getstring(v, 2, &name)) || !name)
		return sq_throwerror(v, "name must be a string");
	if (SQ_FAILED(sq_getstring(v, 3, &text)) || !text)
		return sq_throwerror(v, "text must be a string");
	std::wstring path;
	if (!DataPath(name, path))
		return sq_throwerror(v, "invalid data name (use a-z, 0-9, _ - .)");
	size_t len = strlen(text);
	if (len > kDataMaxSize) {
		Log("PilotBotsDataSave(%s): %u bytes, over the %u byte limit; not saved", name, (unsigned)len, (unsigned)kDataMaxSize);
		PushInteger(v, 0);
		return 1;
	}

	std::wstring tmp = path + L".tmp";
	bool ok = false;
	HANDLE f = CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (f != INVALID_HANDLE_VALUE) {
		DWORD written = 0;
		ok = WriteFile(f, text, (DWORD)len, &written, nullptr) && written == len;
		ok = FlushFileBuffers(f) && ok;
		CloseHandle(f);
		if (ok)
			ok = MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != 0;
		if (!ok)
			DeleteFileW(tmp.c_str());
	}
	if (!ok)
		Log("PilotBotsDataSave(%s): write failed (error %lu)", name, GetLastError());
	PushInteger(v, ok ? 1 : 0);
	return 1;
}

static SQInteger Script_BotSetInput(HSQUIRRELVM v)
{
	BotInput* input = GetBotInputArg(v);
	if (!input)
		return sq_throwerror(v, "invalid bot player");
	float forward, side, pitch, yaw;
	int buttons;
	if (!GetFloatArg(v, 3, forward) || !GetFloatArg(v, 4, side) || !GetFloatArg(v, 5, pitch)
		|| !GetFloatArg(v, 6, yaw) || !GetIntArg(v, 7, buttons))
		return sq_throwerror(v, "expected (entity, float forward, float side, float pitch, float yaw, int buttons)");
	input->forward = std::clamp(forward, -1.0f, 1.0f);
	input->side = std::clamp(side, -1.0f, 1.0f);
	input->pitch = std::clamp(pitch, -89.0f, 89.0f);
	input->yaw = yaw;
	input->heldButtons = buttons;
	input->active = true;
	return 0;
}

static SQInteger Script_BotPressButtons(HSQUIRRELVM v)
{
	BotInput* input = GetBotInputArg(v);
	if (!input)
		return sq_throwerror(v, "invalid bot player");
	int buttons;
	if (!GetIntArg(v, 3, buttons))
		return sq_throwerror(v, "buttons must be an integer");
	input->pulseButtons |= buttons;
	input->active = true;
	return 0;
}

static SQInteger Script_BotClearInput(HSQUIRRELVM v)
{
	BotInput* input = GetBotInputArg(v);
	if (!input)
		return sq_throwerror(v, "invalid bot player");
	*input = {};
	return 0;
}

static SQInteger Script_BotCreate(HSQUIRRELVM v)
{
	int team;
	if (!GetIntArg(v, 2, team))
		return sq_throwerror(v, "team must be an integer");
	const char* requestedName = nullptr;
	if (SQ_FAILED(sq_getstring(v, 3, &requestedName)))
		return sq_throwerror(v, "name must be a string");
	char botName[32] = {};
	if (!CreateBot(team, requestedName, botName, sizeof(botName)))
		botName[0] = '\0';
	sq_pushstring(v, botName, -1);
	return 1;
}

static SQInteger Script_BotGetDebugInfo(HSQUIRRELVM v)
{
	void* player = GetEntityArg(v, 2);
	const int slot = GetPlayerSlot(reinterpret_cast<uintptr_t>(player));
	char text[256];
	if (slot < 0) {
		snprintf(text, sizeof(text), "slot invalido (ent=%p)", player);
	}
	else {
		const BotCmdStats& stats = s_botCmdStats[slot];
		// Short lines: the HUD message gets cut off around 70 characters.
		snprintf(text, sizeof(text),
			"cmds=%u aplic=%u fwd=%.2f btn=0x%X\n"
			"ft_cmd=%.4f ft_antes=%.4f ft_mov=%.4f\n"
			"zerados=%u pausa=%d flags=0x%X\n"
			"acum=%.2f ref=%.2f",
			stats.seen, stats.applied, stats.lastForward, stats.lastButtons,
			stats.lastFrameTime, stats.effFrameTimeBefore, stats.effFrameTime,
			stats.clampFixes, stats.paused, stats.playerFlags,
			stats.accumulated, stats.reference);
	}
	sq_pushstring(v, text, -1);
	return 1;
}

static SQInteger Script_NavGetNodeCount(HSQUIRRELVM v)
{
	const CAI_Network* network = GetAINetwork();
	PushInteger(v, network ? network->nodecount : 0);
	return 1;
}

static SQInteger Script_NavGetNodePosition(HSQUIRRELVM v)
{
	int index;
	if (!GetIntArg(v, 2, index))
		return sq_throwerror(v, "index must be an integer");
	const CAI_Network* network = GetAINetwork();
	if (!network || index < 0 || index >= network->nodecount || !network->nodes[index])
		return sq_throwerror(v, "invalid node index");
	const Vector3f& p = network->nodes[index]->position;
	PushFloatArray(v, { p.x, p.y, p.z });
	return 1;
}

static SQInteger Script_NavFindPath(HSQUIRRELVM v)
{
	float sx, sy, sz, ex, ey, ez;
	int hull;
	if (!GetFloatArg(v, 2, sx) || !GetFloatArg(v, 3, sy) || !GetFloatArg(v, 4, sz)
		|| !GetFloatArg(v, 5, ex) || !GetFloatArg(v, 6, ey) || !GetFloatArg(v, 7, ez) || !GetIntArg(v, 8, hull))
		return sq_throwerror(v, "expected (float sx, float sy, float sz, float ex, float ey, float ez, int hull)");
	if (hull < 0 || hull >= MAX_HULLS)
		return sq_throwerror(v, "invalid hull");
	PushPath(v, { sx, sy, sz }, { ex, ey, ez }, hull, TraverseLimits());
	return 1;
}

static SQInteger Script_NavFindPathPilot(HSQUIRRELVM v)
{
	float sx, sy, sz, ex, ey, ez, maxRise, maxGap;
	int hull;
	if (!GetFloatArg(v, 2, sx) || !GetFloatArg(v, 3, sy) || !GetFloatArg(v, 4, sz)
		|| !GetFloatArg(v, 5, ex) || !GetFloatArg(v, 6, ey) || !GetFloatArg(v, 7, ez) || !GetIntArg(v, 8, hull)
		|| !GetFloatArg(v, 9, maxRise) || !GetFloatArg(v, 10, maxGap))
		return sq_throwerror(v, "expected (float sx, float sy, float sz, float ex, float ey, float ez, int hull, float maxRise, float maxGap)");
	if (hull < 0 || hull >= MAX_HULLS)
		return sq_throwerror(v, "invalid hull");
	TraverseLimits limits;
	limits.active = true;
	limits.maxRise = maxRise;
	limits.maxGap = maxGap;
	PushPath(v, { sx, sy, sz }, { ex, ey, ez }, hull, limits);
	return 1;
}

static SQFuncReg MakeReg(const char* name, SQFUNCTION fn, const char* typeMask, int nparams, const char* ret, const char* args, const char* help)
{
	SQFuncReg r;
	memset(&r, 0, sizeof(r));
	r.squirrelFuncName = r.cppFuncName = name;
	r.helpText = help;
	r.szTypeMask = typeMask;
	r.nparamscheck = nparams;
	r.returnValueTypeText = ret;
	r.argNamesText = args;
	r.unk32 = 32;
	r.pfnBinding = reinterpret_cast<void*>(&SQFuncBindingFn);
	r.pFunction = reinterpret_cast<void*>(fn);
	r.flags = 2;
	return r;
}

// AddSquirrelReg keeps the pointer, so the registrations live for the whole process.
static SQFuncReg g_serverRegs[] = {
	MakeReg("PilotBotsPing", Script_PilotBotsPing, ".", 1, "string", "", "pilotbots.dll status"),
	MakeReg("PilotBotsLog", Script_PilotBotsLog, ".s", 2, "void", "string text", "Append a line to pilotbots.log"),
	MakeReg("PilotBotsBannerPost", Script_PilotBotsBannerPost, ".s", 2, "int", "string text",
		"Queue a banner for the client VM of this process (see PilotBotsBannerPoll). Returns its sequence number."),
	MakeReg("PilotBotsDataLoad", Script_PilotBotsDataLoad, ".s", 2, "string", "string name",
		"Text of %LOCALAPPDATA%\\PilotBots\\learning\\<name>.txt, or an empty string."),
	MakeReg("PilotBotsDataSave", Script_PilotBotsDataSave, ".ss", 3, "int", "string name, string text",
		"Replace %LOCALAPPDATA%\\PilotBots\\learning\\<name>.txt with text. 1 on success, 0 on failure."),
	MakeReg("BotSetInput", Script_BotSetInput, ".Iffffi", 7, "void",
		"entity bot, float forward, float side, float pitch, float yaw, int buttons",
		"Set the movement, view angles and held buttons written into a bot's usercmds."),
	MakeReg("BotPressButtons", Script_BotPressButtons, ".Ii", 3, "void", "entity bot, int buttons",
		"Press buttons for a single usercmd (jump, melee, offhands)."),
	MakeReg("BotClearInput", Script_BotClearInput, ".I", 2, "void", "entity bot", "Stop overriding a bot's usercmds."),
	MakeReg("BotCreate", Script_BotCreate, ".is", 3, "string", "int team, string name",
		"Create a bot player on a team with the given name (empty = BotNN). Returns its name, or an empty string on failure."),
	MakeReg("BotGetDebugInfo", Script_BotGetDebugInfo, ".I", 2, "string", "entity bot", "Usercmd counters for a bot (debugging)."),
	MakeReg("NavGetNodeCount", Script_NavGetNodeCount, ".", 1, "int", "", "Number of nodes in the loaded AI node graph."),
	MakeReg("NavGetNodePosition", Script_NavGetNodePosition, ".i", 2, "array", "int index", "Position of an AI node as [x, y, z]."),
	MakeReg("NavFindPath", Script_NavFindPath, ".ffffffi", 8, "array",
		"float sx, float sy, float sz, float ex, float ey, float ez, int hull",
		"A* path over the AI node graph as a flat [x0, y0, z0, x1, ...] array (empty if unreachable)."),
	MakeReg("NavFindPathPilot", Script_NavFindPathPilot, ".ffffffiff", 10, "array",
		"float sx, float sy, float sz, float ex, float ey, float ez, int hull, float maxRise, float maxGap",
		"Like NavFindPath, but NPC traverse links are only used where a pilot can follow: at most maxRise up and maxGap across."),
};

// Client VM: only what the client scripts need.
static SQFuncReg g_clientRegs[] = {
	MakeReg("PilotBotsBannerPoll", Script_PilotBotsBannerPoll, ".i", 2, "string", "int lastSeq",
		"Banners queued by the server VM after lastSeq: \"<seq>\\x1e<text>\" joined by \\x1d, or an empty string."),
};

//=============================================================================
// Client crash guard: CL_CopyExistingEntity
//=============================================================================
// The frame the entity is delta'd from (info + 0x10) keeps per entity an offset into the client's
// packed-entity buffer at +0x3C. -1 means no stored state: the original reads buffer + 0xFFFFFFFF
// and crashes in engine+0x1D6F60 (seen while a dead human spectates bots). Disconnect instead.
typedef void (*CLCopyExistingEntity_t)(uintptr_t info);
static CLCopyExistingEntity_t g_clCopyOriginal;

static void Hook_CL_CopyExistingEntity(uintptr_t info)
{
	const int newEntity = *reinterpret_cast<int*>(info + 0x28);
	const uintptr_t fromFrame = *reinterpret_cast<uintptr_t*>(info + 0x10);
	if (fromFrame && newEntity >= 0 && newEntity < 2048) {
		const int packedOffset = *reinterpret_cast<const int*>(fromFrame + 0x3C + newEntity * 4);
		if (packedOffset < 0) {
			Log("CL_CopyExistingEntity: entity %d has no stored state; disconnecting instead of crashing", newEntity);
			reinterpret_cast<void(__cdecl*)(const char*, ...)>(g_hostError)(
				"CL_CopyExistingEntity: entity %d has no stored state.\n", newEntity);
			return;
		}
	}
	g_clCopyOriginal(info);
}

//=============================================================================
// Entity count: what fills the entity list ("ED_Alloc: no free edicts")
//=============================================================================
// The engine closes the game when an entity is created with none of its edicts free (4096 on R1Delta 5.1.3), and the
// crash report only shows who asked for the last one. So as the list grows past each mark, and again
// when it's almost full, what is in it goes to pilotbots.log: entities per class, and the models of
// the most common ones. Read the same way ED_Alloc itself does before that error.
typedef void* (*EDAlloc_t)(int);
static EDAlloc_t g_edAllocOriginal;
constexpr int kEdictLogFirst = 1000;		// normal matches were seen to stay around 850
constexpr int kEdictLogStep = 200;
constexpr int kEdictLogFew = 48;			// almost full: this few left...
constexpr ULONGLONG kEdictLogFewMs = 10000;	// ...logged at most this often
constexpr unsigned int kEdictFree = 2;
constexpr unsigned int kEdictFull = 4;

// Class and model of an entity; false for a free edict or one still being set up.
static bool ReadEdict(uintptr_t edict, char* cls, char* model, size_t size)
{
	cls[0] = model[0] = '\0';
	__try {
		const unsigned int flags = *reinterpret_cast<unsigned int*>(edict);
		if (flags & kEdictFree)
			return false;
		const uintptr_t networkable = *reinterpret_cast<uintptr_t*>(edict + 0x28);
		const uintptr_t unknown = *reinterpret_cast<uintptr_t*>(edict + 0x30);
		if (!(flags & kEdictFull) || !networkable || !unknown)
			return true;
		typedef const char* (*GetClassName_t)(uintptr_t);
		typedef const char** (*GetModelName_t)(uintptr_t, const char**);
		const char* name = (*reinterpret_cast<GetClassName_t**>(networkable))[3](networkable);
		if (name)
			strncpy_s(cls, size, name, _TRUNCATE);
		const char* result = nullptr;
		const char** modelName = (*reinterpret_cast<GetModelName_t**>(unknown))[7](unknown, &result);
		if (modelName && *modelName)
			strncpy_s(model, size, *modelName, _TRUNCATE);
		return true;
	}
	__except (EXCEPTION_EXECUTE_HANDLER) {
		return true;
	}
}

static int CountUsedEdicts(uintptr_t edicts, int count)
{
	int used = 0;
	for (int i = 0; i < count; i++) {
		if (!(*reinterpret_cast<unsigned int*>(edicts + i * kEdictSize) & kEdictFree))
			used++;
	}
	return used;
}

typedef std::vector<std::pair<std::string, int>> NameCounts;

static void AddName(NameCounts& counts, const char* name)
{
	for (auto& entry : counts) {
		if (entry.first == name) {
			entry.second++;
			return;
		}
	}
	counts.push_back({ name, 1 });
}

static std::string TopNames(NameCounts& counts, size_t most)
{
	std::stable_sort(counts.begin(), counts.end(), [](const auto& a, const auto& b) { return a.second > b.second; });
	std::string text;
	for (size_t i = 0; i < counts.size() && i < most && text.size() < 800; i++)
		text += (i ? ", " : "") + (counts[i].first.empty() ? std::string("(none)") : counts[i].first) + " " + std::to_string(counts[i].second);
	return text;
}

static void LogEdicts(uintptr_t edicts, int count, int limit, const char* why)
{
	NameCounts classes;
	std::vector<std::pair<std::string, std::string>> all;	// class, model
	char cls[128], model[128];
	for (int i = 0; i < count; i++) {
		if (!ReadEdict(edicts + i * kEdictSize, cls, model, sizeof(cls)))
			continue;
		AddName(classes, cls);
		all.push_back({ cls, model });
	}
	const std::string top = TopNames(classes, 20);
	Log("entities: %s: %d in use, %d slots opened, limit %d", why, (int)all.size(), count, limit);
	Log("entities:   %s", top.c_str());
	for (size_t i = 0; i < classes.size() && i < 3; i++) {
		NameCounts models;
		for (const auto& entry : all) {
			if (entry.first == classes[i].first)
				AddName(models, entry.second.c_str());
		}
		const std::string text = TopNames(models, 8);
		Log("entities:   %s models: %s", classes[i].first.empty() ? "(none)" : classes[i].first.c_str(), text.c_str());
	}
}

static void* Hook_EDAlloc(int index)
{
	static int nextMark = kEdictLogFirst;
	static int lastCount;
	static ULONGLONG lastFewLog;
	const int count = *reinterpret_cast<const int*>(g_engine + kNumEdictsTfo);	// (highest slot opened so far; only goes down on a new map)
	const int limit = *reinterpret_cast<const int*>(g_engine + kMaxEdictsTfo);
	const uintptr_t edicts = *reinterpret_cast<const uintptr_t*>(g_engine + kEdictsTfo);
	if (count < lastCount) {
		nextMark = kEdictLogFirst;
		lastFewLog = 0;
	}
	lastCount = count;
	if (edicts && count >= kEdictLogFirst && count <= limit && limit <= 16384) {
		if (count >= nextMark) {
			while (nextMark <= count)
				nextMark += kEdictLogStep;
			LogEdicts(edicts, count, limit, "growing");
		}
		if (count > limit - kEdictLogFew) {
			const ULONGLONG now = GetTickCount64();
			if ((!lastFewLog || now - lastFewLog >= kEdictLogFewMs) && CountUsedEdicts(edicts, count) > limit - kEdictLogFew) {
				lastFewLog = now;
				LogEdicts(edicts, count, limit, "ALMOST FULL");
			}
		}
	}
	return g_edAllocOriginal(index);
}

//=============================================================================
// Console variables used by the bot scripts and the private match menu
//=============================================================================
constexpr int FCVAR_GAMEDLL = 1 << 2;
constexpr int FCVAR_HIDDEN = 1 << 4;

static bool AddressInModule(uintptr_t addr, const char* module);

struct ConVarDef { const char* name; const char* value; int flags; const char* help; };
static const ConVarDef kConVarDefs[] = {
	{ "pm_bot_count", "0", FCVAR_HIDDEN, "Private match: number of pilot bots (0-10). Managed by script" },
	{ "pm_bot_lethality", "0", FCVAR_HIDDEN, "Private match: pilot bot lethality setting index. Managed by script" },
	{ "delta_bot_fill_target", "0", FCVAR_GAMEDLL, "Fill the match with script-driven bots until humans + bots reach this count (0 = off). Managed by script" },
	{ "delta_bot_difficulty", "1", FCVAR_GAMEDLL, "Bot skill from 0 (easy) to 3 (hard). Managed by script" },
};
constexpr size_t kConVarCount = sizeof(kConVarDefs) / sizeof(kConVarDefs[0]);
// ConVar objects live for the whole process (retail ConVarR1 is 0x88 bytes, R1Delta 5's ConVar 0x98).
static __declspec(align(16)) unsigned char g_conVarStorage[kConVarCount][0x100];

// R1Delta 5.x (TFO engine): the engine inlines the ConVar constructor, so there is nothing to call.
// R1Delta ships its own ConVar class instead (its vtables, process-heap strings, ConVar::Create in
// slot 18 that also registers with the cvar system). We find one of R1Delta's own ConVars through
// ICvar::FindVar, give our objects its two vtables and call its Create, exactly as R1Delta's
// constructor does. Returns false if that is not possible yet (try again later).
static bool RegisterConVarsViaR1Delta()
{
	HMODULE vstdlib = GetModuleHandleA("vstdlib.dll");
	typedef void* (*CreateInterfaceFn)(const char*, int*);
	auto createInterface = vstdlib ? reinterpret_cast<CreateInterfaceFn>(GetProcAddress(vstdlib, "CreateInterface")) : nullptr;
	void* cvar = createInterface ? createInterface("VEngineCvar007", nullptr) : nullptr;
	if (!cvar)
		return false;
	typedef void* (__fastcall* FindVar_t)(void*, const char*);
	auto findVar = (*reinterpret_cast<FindVar_t**>(cvar))[17];	// ICvar::FindVar (TFO vstdlib)

	static const char* const kTemplates[] = { "bot_kick_on_death", "delta_required_addons" };	// R1Delta's own ConVars
	uintptr_t* tmpl = nullptr;
	for (const char* name : kTemplates) {
		auto v = reinterpret_cast<uintptr_t*>(findVar(cvar, name));
		if (v && AddressInModule(v[0], "r1delta.dll") && AddressInModule(v[7], "r1delta.dll")) {
			tmpl = v;
			break;
		}
	}
	if (!tmpl)
		return false;

	for (size_t i = 0; i < kConVarCount; i++) {
		if (findVar(cvar, kConVarDefs[i].name)) {
			Log("convar %s already exists; skipped", kConVarDefs[i].name);
			continue;
		}
		auto obj = reinterpret_cast<uintptr_t*>(g_conVarStorage[i]);
		memset(obj, 0, sizeof(g_conVarStorage[i]));
		obj[0] = tmpl[0];		// ConCommandBase vtable (+0x00)
		obj[7] = tmpl[7];		// IConVar vtable (+0x38)
		typedef void (__fastcall* Create_t)(void*, const char*, const char*, int, const char*, bool, float, bool, float, void*);
		auto create = reinterpret_cast<Create_t*>(obj[0])[18];	// ConVar::Create
		create(obj, kConVarDefs[i].name, kConVarDefs[i].value, kConVarDefs[i].flags, kConVarDefs[i].help, false, 0.0f, false, 0.0f, nullptr);
		if (!findVar(cvar, kConVarDefs[i].name)) {
			// Created before the cvar system was connected: register it ourselves.
			typedef void (__fastcall* Register_t)(void*, void*);
			(*reinterpret_cast<Register_t**>(cvar))[11](cvar, obj);	// ICvar::RegisterConCommand
		}
	}
	return true;
}

static void RegisterConVars()
{
	static bool done;
	if (done || !g_engine)
		return;
	if (SIG_OK(g_engine, kConVarCtor, kSigConVarCtor)) {
		typedef void (*ConVarCtor_t)(void*, const char*, const char*, int, const char*);
		auto ctor = reinterpret_cast<ConVarCtor_t>(g_engine + kConVarCtor);
		for (size_t i = 0; i < kConVarCount; i++)
			ctor(g_conVarStorage[i], kConVarDefs[i].name, kConVarDefs[i].value, kConVarDefs[i].flags, kConVarDefs[i].help);
		done = true;
		Log("convars registered (engine constructor)");
		return;
	}
	if (RegisterConVarsViaR1Delta()) {
		done = true;
		Log("convars registered (R1Delta ConVar class)");
	}
}

//=============================================================================
// Hooks
//=============================================================================
typedef void* (*CreateNewVM_t)(__int64, int, unsigned int);
static CreateNewVM_t g_createNewVMOriginal;

static bool HookOne(const char* name, uintptr_t target, void* detour, void** original)
{
	MH_STATUS s = MH_CreateHook(reinterpret_cast<void*>(target), detour, original);
	if (s == MH_OK)
		s = MH_EnableHook(reinterpret_cast<void*>(target));
	if (s == MH_OK) {
		Log("hook %s: ok (0)", name);
		return true;
	}
	// MH_ERROR_MEMORY_ALLOC (9): no free memory near the target for the trampoline.
	Log("hook %s: FAILED (%d)%s at %p", name, s, s == MH_ERROR_MEMORY_ALLOC ? " no free memory near the target" : "",
		reinterpret_cast<void*>(target));
	return false;
}

// Server script errors ("SCRIPT ERROR: ..." + "CALLSTACK" + frames) only reach the console and
// R1Delta's telemetry; the game writes no console log. Copy them to pilotbots.log. Hooked on top
// of R1Delta's replacement of the VM print function (installed late, see InstallLateHooks).
typedef void (*ServerPrint_t)(void*, const char*, ...);
static ServerPrint_t g_serverPrintOriginal;
static int s_errorLinesLeft;
static int s_errorBudget = 400;	// lines per session, in case something errors every frame

static void Hook_ServerPrint(void* vm, const char* fmt, ...)
{
	char text[2048];
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(text, sizeof(text), fmt ? fmt : "", ap);
	va_end(ap);

	if (strstr(text, "SCRIPT ERROR"))
		s_errorLinesLeft = 24;
	if (s_errorLinesLeft > 0 && s_errorBudget > 0) {
		s_errorLinesLeft--;
		s_errorBudget--;
		size_t len = strlen(text);
		while (len && (text[len - 1] == '\n' || text[len - 1] == '\r'))
			text[--len] = '\0';
		if (len)
			Log("server: %s", text);
		text[len] = '\n';	// restore for the original print
		text[len + 1 < sizeof(text) ? len + 1 : len] = '\0';
	}
	g_serverPrintOriginal(vm, "%s", text);
}

// server.dll/engine.dll hooks, installed after R1Delta's own (R1Delta hooks server.dll when it
// loads; the first script VM is created later). PlayerMoveRunCommand waits for R1Delta's JMP so
// R1Delta's prologue check still passes; once the server VM exists R1Delta had its chance.
static void InstallLateHooks(bool serverVM)
{
	static bool done;
	if (done)
		return;
	g_server = ServerModule();
	g_engine = reinterpret_cast<uintptr_t>(GetModuleHandleA("engine.dll"));
	if (!g_server || !g_engine)
		return;
	const uintptr_t runCommand = g_server + kPlayerMoveRunCommand;
	if (!IsJmp(runCommand) && !serverVM)
		return;	// R1Delta has not hooked it yet; try again on the next VM
	done = true;

	if (!SIG_OR_JMP(g_server, kPlayerMoveRunCommand, kSigRunCommand)
		|| !SIG_OR_JMP(g_server, kChangeTeam, kSigChangeTeam)
		|| !SIG_OK(g_server, kClientFullyConnected, kSigClientFullyConnected)) {
		Log("server.dll bytes do not match; bot hooks NOT installed");
		return;
	}
	bool ok = HookOne("PlayerMoveRunCommand", runCommand, reinterpret_cast<void*>(&Hook_PlayerMoveRunCommand), reinterpret_cast<void**>(&g_runCommandOriginal));
	ok = HookOne("ChangeTeam", g_server + kChangeTeam, reinterpret_cast<void*>(&Hook_ChangeTeam), reinterpret_cast<void**>(&g_changeTeamOriginal)) && ok;
	uintptr_t clCopy = 0;
	if (SIG_OR_JMP(g_engine, kCLCopyExistingEntity, kSigCLCopyExistingEntity) && SIG_OK(g_engine, kHostError, kSigHostError)) {
		clCopy = g_engine + kCLCopyExistingEntity;
		g_hostError = g_engine + kHostError;
	}
	else if (SIG_OR_JMP(g_engine, kCLCopyExistingEntityTfo, kSigCLCopyExistingEntityTfo) && SIG_OK(g_engine, kHostErrorTfo, kSigHostError)) {
		clCopy = g_engine + kCLCopyExistingEntityTfo;
		g_hostError = g_engine + kHostErrorTfo;
	}
	if (clCopy)
		HookOne("CL_CopyExistingEntity", clCopy, reinterpret_cast<void*>(&Hook_CL_CopyExistingEntity), reinterpret_cast<void**>(&g_clCopyOriginal));
	else
		Log("engine.dll bytes do not match; CL_CopyExistingEntity guard NOT installed");
	// R1Delta 5.1.3 hooks ED_Alloc too: its JMP replaces the first bytes, and the rest still has to match.
	if (SIG_OK(g_engine, kEDAllocTfo, kSigEDAllocTfo)
		|| (IsJmp(g_engine + kEDAllocTfo) && Matches(g_engine + kEDAllocTfo + kEDAllocBody, kSigEDAllocTfo + kEDAllocBody, sizeof(kSigEDAllocTfo) - kEDAllocBody)))
		HookOne("ED_Alloc", g_engine + kEDAllocTfo, reinterpret_cast<void*>(&Hook_EDAlloc), reinterpret_cast<void**>(&g_edAllocOriginal));
	else
		Log("engine.dll bytes do not match; entity count NOT installed");
	if (g_lb && SIG_OR_JMP(g_launcher, g_lb->serverPrint, kSigServerPrint))
		HookOne("server script print", g_launcher + g_lb->serverPrint, reinterpret_cast<void*>(&Hook_ServerPrint), reinterpret_cast<void**>(&g_serverPrintOriginal));
	s_lateHooksOk = ok;
}

static bool AddressInModule(uintptr_t addr, const char* module)
{
	HMODULE m = GetModuleHandleA(module);
	if (!m)
		return false;
	auto dos = reinterpret_cast<IMAGE_DOS_HEADER*>(m);
	auto nt = reinterpret_cast<IMAGE_NT_HEADERS*>(reinterpret_cast<uintptr_t>(m) + dos->e_lfanew);
	uintptr_t base = reinterpret_cast<uintptr_t>(m);
	return addr >= base && addr < base + nt->OptionalHeader.SizeOfImage;
}

// Our menu strings live in resource/pilotbots_<language>.txt rather than in R1Delta's
// delta_<language>.txt, which other mods ship their own copy of (an addon's copy wins and drops
// ours). Added on every UI VM, before its menus load; adding the same file again just refreshes it.
static void LoadLocalization()
{
	HMODULE localize = GetModuleHandleA("localize.dll");
	if (!localize)
		return;
	typedef void* (*CreateInterfaceFn)(const char*, int*);
	auto createInterface = reinterpret_cast<CreateInterfaceFn>(GetProcAddress(localize, "CreateInterface"));
	void* iface = createInterface ? createInterface("Localize_001", nullptr) : nullptr;
	if (!iface)
		return;
	// ILocalize::AddFile (vtable slot 8, the call R1Delta uses for delta_%language%.txt)
	typedef bool (__fastcall* AddFile_t)(void*, const char*, const char*, bool);
	auto addFile = (*reinterpret_cast<AddFile_t**>(iface))[8];
	const bool ok = addFile(iface, "resource/pilotbots_%language%.txt", "GAME", false);
	static bool logged;
	if (!logged) {
		logged = true;
		Log("localization resource/pilotbots_%%language%%.txt: %s", ok ? "ok" : "NOT FOUND");
	}
}

static void* Hook_CreateNewVM(__int64 a1, int a2, unsigned int context)
{
	void* vm = g_createNewVMOriginal(a1, a2, context);
	InstallLateHooks(context == 0);
	RegisterConVars();	// no-op once done; retries if the cvar system was not ready at server.dll load
	if (vm && context == 2)	// 2 = UI VM
		LoadLocalization();
	if (vm && context == 1) {	// 1 = client VM
		for (SQFuncReg& r : g_clientRegs)
			g_addSquirrelReg(vm, &r);
		Log("CreateNewVM: client VM %p, %d natives registered", vm, (int)(sizeof(g_clientRegs) / sizeof(g_clientRegs[0])));
		return vm;
	}
	if (!vm || context != 0)	// 0 = server VM
		return vm;

	// R1Delta replaces the server VM with a static stand-in inside its own DLL (tier0.dll in 2.x,
	// r1delta.dll in 5.x). If we got that one, our hook is the outer one and registering into it
	// would corrupt R1Delta's object.
	if (AddressInModule(reinterpret_cast<uintptr_t>(vm), "tier0.dll") || AddressInModule(reinterpret_cast<uintptr_t>(vm), "r1delta.dll")) {
		Log("CreateNewVM: got R1Delta's fake server VM %p; hook order wrong, natives NOT registered", vm);
		return vm;
	}
	for (SQFuncReg& r : g_serverRegs)
		g_addSquirrelReg(vm, &r);
	Log("CreateNewVM: server VM %p, %d natives registered", vm, (int)(sizeof(g_serverRegs) / sizeof(g_serverRegs[0])));
	return vm;
}

static void InstallVMHook()
{
	static bool done;
	if (done)
		return;
	done = true;

	g_launcher = reinterpret_cast<uintptr_t>(GetModuleHandleA("launcher.dll"));
	if (!g_launcher) {
		Log("launcher.dll not loaded (dedicated server?); doing nothing");
		return;
	}
	// Pick the launcher build whose bytes match. CreateNewVM may already carry R1Delta's JMP
	// (R1Delta 5 can hook it before engine.dll loads); then ours ends up as the outer hook.
	for (const LauncherBuild& b : kLauncherBuilds) {
		if (SIG_OK(g_launcher, b.addSquirrelReg, kSigAddSquirrelReg)
			&& Matches(g_launcher + b.sqPushString, b.sigPushString, b.sigPushStringLen)
			&& Matches(g_launcher + b.sqPushFloat, b.sigPushFloat, b.sigPushFloatLen)
			&& (Matches(g_launcher + b.createNewVM, b.sigCreateNewVM, b.sigCreateNewVMLen) || IsJmp(g_launcher + b.createNewVM))) {
			g_lb = &b;
			break;
		}
	}
	if (!g_lb) {
		Log("launcher.dll bytes do not match any known build (unknown R1Delta version?); doing nothing");
		return;
	}
	const bool createVMHooked = IsJmp(g_launcher + g_lb->createNewVM);
	Log("launcher.dll build: %s%s", g_lb->name, createVMHooked ? " (CreateNewVM already hooked by R1Delta)" : "");
	g_addSquirrelReg = reinterpret_cast<AddSquirrelReg_t>(g_launcher + g_lb->addSquirrelReg);
	sq_getstring = reinterpret_cast<decltype(sq_getstring)>(g_launcher + g_lb->sqGetString);
	sq_getinteger = reinterpret_cast<decltype(sq_getinteger)>(g_launcher + g_lb->sqGetInteger);
	sq_getfloat = reinterpret_cast<decltype(sq_getfloat)>(g_launcher + g_lb->sqGetFloat);
	sq_getstackobj = reinterpret_cast<decltype(sq_getstackobj)>(g_launcher + g_lb->sqGetStackObj);
	sq_pushstring = reinterpret_cast<decltype(sq_pushstring)>(g_launcher + g_lb->sqPushString);
	if (g_lb->pushTakesVMFirst) {
		sq_pushinteger_tfo = reinterpret_cast<decltype(sq_pushinteger_tfo)>(g_launcher + g_lb->sqPushInteger);
		sq_pushfloat_tfo = reinterpret_cast<decltype(sq_pushfloat_tfo)>(g_launcher + g_lb->sqPushFloat);
	}
	else {
		sq_pushinteger_r1 = reinterpret_cast<decltype(sq_pushinteger_r1)>(g_launcher + g_lb->sqPushInteger);
		sq_pushfloat_r1 = reinterpret_cast<decltype(sq_pushfloat_r1)>(g_launcher + g_lb->sqPushFloat);
	}
	sq_newarray = reinterpret_cast<decltype(sq_newarray)>(g_launcher + g_lb->sqNewArray);
	sq_arrayappend = reinterpret_cast<decltype(sq_arrayappend)>(g_launcher + g_lb->sqArrayAppend);
	sq_throwerror = reinterpret_cast<decltype(sq_throwerror)>(g_launcher + g_lb->sqThrowError);

	MH_STATUS s = MH_Initialize();
	if (s != MH_OK && s != MH_ERROR_ALREADY_INITIALIZED) {
		Log("MH_Initialize failed: %d", s);
		return;
	}
	HookOne("CreateNewVM", g_launcher + g_lb->createNewVM, reinterpret_cast<void*>(&Hook_CreateNewVM), reinterpret_cast<void**>(&g_createNewVMOriginal));
}

//=============================================================================
// Compatibility addons (Frontier Overhaul / R1.5Delta AllStar)
//=============================================================================
// The installer always puts PilotBots.Compat_AllStar and PilotBots.Compat_FO_AllStar in the game's
// r1\addons, also when FO or AllStar are not there yet (people install them after Pilot Bots). Each
// time the game starts, before r1delta.dll reads r1\addonlist.txt, they are turned on or off here: on
// only when the addon they were built from is there, enabled, and the very version they were merged
// with (the SHA1 lists in bin_delta\pilotbots_compat, the same checks as installer\PilotBots.iss).
// Without that, AllStar's merged scripts would run on a game that does not have AllStar.
// Runs in DllMain (loader lock): plain file and registry calls only, SHA1 computed here.
static const char* const kCompatAS = "PilotBots.Compat_AllStar";
static const char* const kCompatBoth = "PilotBots.Compat_FO_AllStar";

static std::string Lower(std::string s)
{
	for (char& c : s)
		c = (char)tolower((unsigned char)c);
	return s;
}

// The quoted text after "Key" ("addontitle" "Name"), as QuotedAfter in the installer.
static std::string QuotedAfter(const std::string& data, const std::string& key)
{
	size_t p = Lower(data).find(Lower("\"" + key + "\""));
	if (p == std::string::npos)
		return std::string();
	size_t a = data.find('"', p + key.size() + 2);
	if (a == std::string::npos)
		return std::string();
	size_t b = data.find('"', a + 1);
	if (b == std::string::npos)
		return std::string();
	return data.substr(a + 1, b - a - 1);
}

static std::string FirstQuoted(const std::string& line)
{
	size_t a = line.find('"');
	if (a == std::string::npos)
		return std::string();
	size_t b = line.find('"', a + 1);
	if (b == std::string::npos)
		return std::string();
	return line.substr(a + 1, b - a - 1);
}

static bool DirExistsW(const std::wstring& dir)
{
	DWORD a = GetFileAttributesW(dir.c_str());
	return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}

static bool FileExistsW(const std::wstring& path)
{
	DWORD a = GetFileAttributesW(path.c_str());
	return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

// Every file under base + rel, as paths relative to base.
static void CollectFilesW(const std::wstring& base, const std::wstring& rel, std::vector<std::wstring>& out)
{
	WIN32_FIND_DATAW fd;
	HANDLE h = FindFirstFileW((base + rel + L"*").c_str(), &fd);
	if (h == INVALID_HANDLE_VALUE)
		return;
	do {
		if (!wcscmp(fd.cFileName, L".") || !wcscmp(fd.cFileName, L".."))
			continue;
		if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
			CollectFilesW(base, rel + fd.cFileName + L"\\", out);
		else
			out.push_back(rel + fd.cFileName);
	} while (FindNextFileW(h, &fd));
	FindClose(h);
}

// Folder name of the addon whose addoninfo.txt has this title; empty if none.
static std::wstring FindAddonByTitle(const std::wstring& addons, const std::string& title)
{
	std::wstring found;
	WIN32_FIND_DATAW fd;
	HANDLE h = FindFirstFileW((addons + L"*").c_str(), &fd);
	if (h == INVALID_HANDLE_VALUE)
		return found;
	do {
		if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) || !wcscmp(fd.cFileName, L".") || !wcscmp(fd.cFileName, L".."))
			continue;
		std::string info;
		if (ReadWholeFile(addons + fd.cFileName + L"\\addoninfo.txt", info) && SameText(QuotedAfter(info, "addontitle"), title)) {
			found = fd.cFileName;
			break;
		}
	} while (FindNextFileW(h, &fd));
	FindClose(h);
	return found;
}

// Enabled in addonlist.txt; an addon missing from the list is added enabled by R1Delta.
static bool AddonEnabled(const std::vector<std::string>& list, const std::string& name)
{
	bool enabled = true;
	for (const std::string& line : list)
		if (SameText(FirstQuoted(line), name))
			enabled = QuotedAfter(line, name) == "1";
	return enabled;
}

static std::string U8(const std::wstring& w)
{
	std::string s;
	int n = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), (int)w.size(), nullptr, 0, nullptr, nullptr);
	if (n > 0) {
		s.resize(n);
		WideCharToMultiByte(CP_UTF8, 0, w.c_str(), (int)w.size(), &s[0], n, nullptr, nullptr);
	}
	return s;
}

static void UpdateCompatAddons(HMODULE module)
{
	// bin_delta\pilotbots_compat\, and the client folder two levels above bin_delta
	wchar_t self[MAX_PATH];
	DWORD n = GetModuleFileNameW(module, self, MAX_PATH);
	if (!n || n >= MAX_PATH)
		return;
	std::wstring binDelta(self);
	binDelta.resize(binDelta.rfind(L'\\') + 1);
	const std::wstring data = binDelta + L"pilotbots_compat\\";
	std::string compatTxt;
	if (!ReadWholeFile(data + L"compat.txt", compatTxt))
		return;	// installed without the compatibility files
	std::string wantVersion, asTitle, foTitle;
	for (const std::string& line : SplitLines(compatTxt)) {
		size_t eq = line.find('=');
		if (eq == std::string::npos)
			continue;
		std::string key = Trim(line.substr(0, eq)), value = Trim(line.substr(eq + 1));
		if (key == "client_version") wantVersion = value;
		else if (key == "allstar_title") asTitle = value;
		else if (key == "fo_title") foTitle = value;
	}

	std::wstring client = binDelta.substr(0, binDelta.size() - 1);	// ...\r1delta\bin_delta
	client.resize(client.rfind(L'\\'));								// ...\r1delta
	client.resize(client.rfind(L'\\') + 1);							// client folder
	std::string sqVersion, version;
	if (ReadWholeFile(client + L"sq.version", sqVersion)) {
		size_t a = sqVersion.find("<version>"), b = sqVersion.find("</version>");
		if (a != std::string::npos && b != std::string::npos && b > a)
			version = Trim(sqVersion.substr(a + 9, b - a - 9));
	}

	// The game folder: where the installer looked (HKCU\Software\R1Delta\InstallPath), else the working directory
	std::wstring root;
	wchar_t buf[MAX_PATH];
	DWORD size = sizeof(buf);
	if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\R1Delta", L"InstallPath", RRF_RT_REG_SZ, nullptr, buf, &size) == ERROR_SUCCESS)
		root = buf;
	else if (GetCurrentDirectoryW(MAX_PATH, buf))
		root = buf;
	if (!root.empty() && root.back() != L'\\')
		root += L'\\';
	root += L"r1\\";
	const std::wstring addons = root + L"addons\\";
	const bool haveAS = DirExistsW(addons + Widen(kCompatAS));
	const bool haveBoth = DirExistsW(addons + Widen(kCompatBoth));
	if (!haveAS && !haveBoth)
		return;

	const std::wstring listFile = root + L"addonlist.txt";
	std::string listData;
	const bool hadList = ReadWholeFile(listFile, listData);
	const std::vector<std::string> oldLines = hadList ? SplitLines(listData) : std::vector<std::string>();

	const std::wstring allStar = FindAddonByTitle(addons, asTitle);
	const std::wstring fo = FindAddonByTitle(addons, foTitle);
	bool wantAS = false, wantBoth = false;
	const char* why = "";
	if (version != wantVersion)
		why = "made for another R1Delta version";
	else if (allStar.empty())
		why = "AllStar not installed";
	else if (!AddonEnabled(oldLines, U8(allStar)))
		why = "AllStar disabled";
	else {
		// AllStar is exactly the one merged: the same script and text files, none more
		const std::wstring asDir = addons + allStar + L"\\";
		size_t count = 0;
		if (MatchesFingerprint(data + L"allstar.sha1", asDir, count)) {
			std::vector<std::wstring> files;
			CollectFilesW(asDir, L"scripts\\", files);
			CollectFilesW(asDir, L"resource\\", files);
			wantAS = files.size() == count;
		}
		if (!wantAS)
			why = "AllStar is not the version the compatibility was made for";
		else if (fo.empty() || !AddonEnabled(oldLines, U8(fo)))
			why = fo.empty() ? "Frontier Overhaul not installed" : "Frontier Overhaul disabled";
		else {
			// the files FO and AllStar have in common are exactly the merged ones, with the expected content
			const std::wstring foDir = addons + fo + L"\\";
			if (MatchesFingerprint(data + L"fo.sha1", foDir, count)) {
				std::vector<std::wstring> files;
				CollectFilesW(asDir, L"", files);
				size_t common = 0;
				for (const std::wstring& f : files)
					if (_wcsicmp(f.c_str(), L"addoninfo.txt") != 0 && FileExistsW(foDir + f))
						common++;
				wantBoth = common == count;
			}
			why = wantBoth ? "" : "Frontier Overhaul is not the version the compatibility was made for";
		}
	}
	wantAS = wantAS && haveAS;
	wantBoth = wantBoth && haveBoth;

	// The compatibility addons first (the entry higher in the list wins), then the rest as it was
	std::vector<std::string> lines;
	for (const std::string& line : oldLines)
		if (!SameText(FirstQuoted(line), kCompatAS) && !SameText(FirstQuoted(line), kCompatBoth))
			lines.push_back(line);
	if (lines.empty()) {
		lines.push_back("\"AddonList\"");
		lines.push_back("{");
		lines.push_back("}");
	}
	size_t top = 0;
	while (top < lines.size() && Trim(lines[top]) != "{")
		top++;
	if (top == lines.size()) {
		Log("compat: %s has no '{', left as it is", U8(listFile).c_str());
		return;
	}
	std::vector<std::string> entries;
	if (haveBoth)
		entries.push_back(std::string("\t\"") + kCompatBoth + "\"\t\t\"" + (wantBoth ? "1" : "0") + "\"");
	if (haveAS)
		entries.push_back(std::string("\t\"") + kCompatAS + "\"\t\t\"" + (wantAS ? "1" : "0") + "\"");
	lines.insert(lines.begin() + top + 1, entries.begin(), entries.end());

	Log("compat: R1Delta %s, AllStar %s, Frontier Overhaul %s -> %s %s, %s %s%s%s%s",
		version.c_str(), allStar.empty() ? "-" : U8(allStar).c_str(), fo.empty() ? "-" : U8(fo).c_str(),
		kCompatAS, wantAS ? "on" : "off", kCompatBoth, wantBoth ? "on" : "off", *why ? " (" : "", why, *why ? ")" : "");
	if (lines == oldLines)
		return;
	std::string out;
	for (const std::string& line : lines)
		out += line + "\r\n";
	HANDLE f = CreateFileW(listFile.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
	DWORD written = 0;
	bool ok = f != INVALID_HANDLE_VALUE && WriteFile(f, out.data(), (DWORD)out.size(), &written, nullptr) && written == out.size();
	if (f != INVALID_HANDLE_VALUE)
		CloseHandle(f);
	Log("compat: addonlist.txt %s", ok ? "updated" : "could not be written");
}

//=============================================================================
// Loader notifications
//=============================================================================
// engine.dll load: after R1Delta's tier0 DllMain (which binary-patches launcher.dll), before
// server.dll, where R1Delta hooks CreateNewVM on top of ours.
// server.dll load: the engine is initialized by then, so its ConVar constructor can run (R1Delta
// registers its own convars at the same point).
struct LdrDllLoadedData {
	ULONG Flags;
	PCUNICODE_STRING FullDllName;
	PCUNICODE_STRING BaseDllName;
	PVOID DllBase;
	ULONG SizeOfImage;
};
typedef VOID(CALLBACK* LdrNotificationFn)(ULONG, const LdrDllLoadedData*, PVOID);
typedef NTSTATUS(NTAPI* LdrRegisterDllNotification_t)(ULONG, LdrNotificationFn, PVOID, PVOID*);
static PVOID g_notifyCookie;

static bool NameIs(const UNICODE_STRING* name, const wchar_t* expected)
{
	const size_t len = wcslen(expected);
	return name->Length == len * sizeof(wchar_t) && _wcsnicmp(name->Buffer, expected, len) == 0;
}

static VOID CALLBACK OnDllNotification(ULONG reason, const LdrDllLoadedData* data, PVOID)
{
	if (reason != 1 || !data || !data->BaseDllName || !data->BaseDllName->Buffer)	// 1 = loaded
		return;
	if (NameIs(data->BaseDllName, L"engine.dll")) {
		InstallVMHook();
	}
	else if ((NameIs(data->BaseDllName, L"server_local.dll") || NameIs(data->BaseDllName, L"server.dll")) && g_launcher) {
		g_engine = reinterpret_cast<uintptr_t>(GetModuleHandleA("engine.dll"));
		RegisterConVars();
	}
}

extern "C" __declspec(dllexport) int PilotBots_Init()
{
	// Exported so the import entry the installer adds to tier0.dll has something to bind to.
	return 1;
}

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID)
{
	if (reason == DLL_PROCESS_ATTACH) {
		DisableThreadLibraryCalls(module);
		InitLogPath(module);
		char exe[MAX_PATH] = {};
		GetModuleFileNameA(nullptr, exe, MAX_PATH);
		Log("loaded, version %s, process %s", PILOTBOTS_VERSION, exe);
		UpdateCompatAddons(module);
		auto reg = reinterpret_cast<LdrRegisterDllNotification_t>(
			GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "LdrRegisterDllNotification"));
		if (reg)
			reg(0, &OnDllNotification, nullptr, &g_notifyCookie);
	}
	return TRUE;
}
