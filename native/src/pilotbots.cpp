// pilotbots.dll - native side of Pilot Bots for R1Delta 5.x (Titanfall Online binaries).
//
// The installer adds this DLL to the import table of R1Delta's stub module bin_delta\nmcogame64.dll,
// which R1Delta loads before launcher.dll. Nothing here links against R1Delta: everything goes to the
// TFO game binaries (launcher.dll hosts vscript, server_local.dll is the listen server).
//
// R1Delta 5 binds its own hooks with Detours when each game module loads and refuses to start if the
// bytes it expects at a hook target were changed. So every hook here goes on top of R1Delta's: a
// target is hooked only once its prologue is R1Delta's jump (our DLL load notification is registered
// after R1Delta's, so for each module R1Delta's callback has already run).
//
// - launcher CScriptManager::CreateVM: after the VM is created, register our natives into it.
// - server CPlayerMove::RunCommand: write the scripted input into bot usercmds.
// - server CPortal_Player::ChangeTeam: put a new bot on the requested team.
// ConVars are created by cloning an engine ConVar and registering it through ICvar (TFO inlines its
// ConVar constructors, so there is no constructor to call).

#include <windows.h>
#include <winternl.h>
#include <algorithm>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <queue>
#include <vector>
#include "MinHook.h"

#include "version.h"

//=============================================================================
// Log: pilotbots.log next to this DLL (r1delta\bin_delta).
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
// Game binaries (TFO, as shipped in R1Delta 5.x bin_tfo; the launcher checks their hashes)
//=============================================================================
static uintptr_t g_launcher;
static uintptr_t g_server;

static bool Matches(uintptr_t addr, const unsigned char* sig, size_t len)
{
	return memcmp(reinterpret_cast<const void*>(addr), sig, len) == 0;
}

// R1Delta's Detours hook: jmp rel32, or jmp [rip+x].
static bool IsHooked(uintptr_t addr)
{
	const unsigned char* p = reinterpret_cast<const unsigned char*>(addr);
	return p[0] == 0xE9 || (p[0] == 0xFF && p[1] == 0x25);
}

// launcher.dll (vscript)
static const uintptr_t kCreateVM = 0x1C2A0;			// CScriptManager::CreateVM (hooked by R1Delta)
static const uintptr_t kSqPushString = 0x2BE30;
static const uintptr_t kSqPushInteger = 0x2BF30;
static const uintptr_t kSqPushFloat = 0x2C000;
static const uintptr_t kSqNewArray = 0x2C200;
static const uintptr_t kSqArrayAppend = 0x2C400;
static const uintptr_t kSqGetString = 0x2D170;
static const uintptr_t kSqThrowError = 0x2E720;
static const unsigned int kVMRegisterFunctionSlot = 35;	// CSquirrelVM::RegisterFunction (launcher 0x22900)

// server_local.dll
static const uintptr_t kGpGlobals = 0xC310C0;		// CServerGameDLL::DLLInit stores pGlobals here
static const uintptr_t kPlayerMoveRunCommand = 0x514F00;	// hooked by R1Delta
static const uintptr_t kChangeTeam = 0x554660;		// CPortal_Player::ChangeTeam, hooked by R1Delta
static const uintptr_t kClientFullyConnected = 0x1499E0;
static const uintptr_t kAINetworkManager = 0xC31898;
static const uintptr_t kClampPlayerFrameTimeParent = 0xB5A980;	// sv_clampPlayerFrameTime (0xB5A940) m_pParent
static const uintptr_t kClampFrameTimeBase = 0xC310F8;
static const uintptr_t kClampFrameTimeOffset = 0xC31100;

// Original bytes (the same patterns R1Delta 5.1 checks).
static const unsigned char kSigSqPushString[] = { 0x40, 0x57, 0x48, 0x83, 0xEC, 0x30, 0x48, 0xC7, 0x44, 0x24, 0x20, 0xFE, 0xFF, 0xFF, 0xFF };
static const unsigned char kSigSqPushFloat[] = { 0x48, 0x83, 0xEC, 0x48, 0x48, 0xC7, 0x44, 0x24, 0x20, 0xFE, 0xFF, 0xFF, 0xFF };
static const unsigned char kSigClientFullyConnected[] = { 0x40, 0x53, 0x48, 0x83, 0xEC, 0x20, 0xF6, 0x02, 0x04, 0x74, 0x06 };

//=============================================================================
// Squirrel API (launcher.dll). sq_getinteger/getfloat/getstackobj are inlined in TFO, so they are
// rebuilt here from the VM stack.
//=============================================================================
typedef int SQInteger;
typedef SQInteger SQRESULT;
typedef float SQFloat;
typedef struct SQVM* HSQUIRRELVM;
typedef SQInteger (*SQFUNCTION)(HSQUIRRELVM);
#define SQ_FAILED(r) ((r) < 0)

struct SQObject {
	unsigned int type;
	unsigned int pad;
	union {
		void* pointer;
		SQInteger nInteger;
		SQFloat fFloat;
	};
};
static_assert(sizeof(SQObject) == 0x10, "SQObject layout");

constexpr unsigned int kRtMask = 0x00FFFFFF;
constexpr unsigned int kRtInteger = 0x2;
constexpr unsigned int kRtFloat = 0x4;
constexpr unsigned int kRtInstance = 0x8000;

// SQVM: _stack (sqvector, _vals first) at 0x30, _top at 0x50, _stackbase at 0x54.
static const SQObject* StackGet(HSQUIRRELVM v, SQInteger idx)
{
	const uintptr_t vm = reinterpret_cast<uintptr_t>(v);
	const SQObject* vals = *reinterpret_cast<SQObject* const*>(vm + 0x30);
	const SQInteger top = *reinterpret_cast<const SQInteger*>(vm + 0x50);
	const SQInteger base = *reinterpret_cast<const SQInteger*>(vm + 0x54);
	const SQInteger pos = idx >= 0 ? idx + base - 1 : top + idx;
	if (!vals || pos < 0 || pos >= top)
		return nullptr;
	return &vals[pos];
}

static SQRESULT (*sq_getstring)(HSQUIRRELVM, SQInteger, const char**);
static void (*sq_pushstring)(HSQUIRRELVM, const char*, SQInteger);
static void (*sq_pushinteger)(HSQUIRRELVM, SQInteger);
static void (*sq_pushfloat)(HSQUIRRELVM, SQFloat);
static void (*sq_newarray)(HSQUIRRELVM, SQInteger);
static SQRESULT (*sq_arrayappend)(HSQUIRRELVM, SQInteger);
static SQRESULT (*sq_throwerror)(HSQUIRRELVM, const char*);

// ScriptFunctionBinding_t (R1Delta public/vscript/ivscript.h), registered with SF_RAW_FUNC.
struct ScriptVariant {
	union {
		HSQUIRRELVM hVM;
		int nInt;
		void* pointer;
	};
	short type;
	short flags;
	int pad;
};
static_assert(sizeof(ScriptVariant) == 0x10, "ScriptVariant_t layout");

struct ScriptFunctionBinding {
	const char* scriptName;			// 0x00
	const char* function;			// 0x08
	const char* description;		// 0x10
	const char* typeMask;			// 0x18
	int paramsCheck;				// 0x20
	const char* returnTypeText;		// 0x28
	const char* parametersText;		// 0x30
	int returnType;					// 0x38 FIELD_VOID
	char parameters[0x20];			// 0x40 CUtlVector<ScriptDataType_t>, empty
	void* (*binding)(void*, void*, ScriptVariant*, int, ScriptVariant*);	// 0x60
	void* pFunction;				// 0x68
	unsigned int flagsBits;			// 0x70 SF_RAW_FUNC
};
static_assert(offsetof(ScriptFunctionBinding, paramsCheck) == 0x20, "binding layout");
static_assert(offsetof(ScriptFunctionBinding, returnType) == 0x38, "binding layout");
static_assert(offsetof(ScriptFunctionBinding, binding) == 0x60, "binding layout");
static_assert(offsetof(ScriptFunctionBinding, flagsBits) == 0x70, "binding layout");
static_assert(sizeof(ScriptFunctionBinding) == 0x78, "binding layout");

constexpr short kFieldInteger = 5;
constexpr unsigned int kSfRawFunc = 0x02;

static void* RawFunctionThunk(void* pFunction, void*, ScriptVariant* args, int, ScriptVariant* ret)
{
	ret->nInt = reinterpret_cast<SQFUNCTION>(pFunction)(args[0].hVM);
	ret->type = kFieldInteger;
	return nullptr;
}

// Script_GetNativeInstance from R1Delta 5: the instance's ScriptInstanceContext_t must be of class
// CBaseEntity or one derived from it; the entity is behind the class's instance helper.
static void* GetEntityArg(HSQUIRRELVM v, SQInteger index)
{
	const SQObject* obj = StackGet(v, index);
	if (!obj || (obj->type & kRtMask) != kRtInstance || !obj->pointer)
		return nullptr;
	const uintptr_t inst = reinterpret_cast<uintptr_t>(obj->pointer);
	const uintptr_t ctx = *reinterpret_cast<uintptr_t*>(inst + 0x40);	// SQInstance::_userpointer
	if (!ctx)
		return nullptr;
	void* const instance = *reinterpret_cast<void**>(ctx);				// m_pInstance
	const uintptr_t desc = *reinterpret_cast<uintptr_t*>(ctx + 8);		// m_pDesc
	if (!instance || !desc)
		return nullptr;
	uintptr_t d = desc;
	while (d) {
		const char* name = *reinterpret_cast<const char**>(d);			// m_pszScriptName
		if (name && strcmp(name, "CBaseEntity") == 0)
			break;
		d = *reinterpret_cast<uintptr_t*>(d + 0x18);						// m_pBaseDesc
	}
	if (!d)
		return nullptr;
	void* const helper = *reinterpret_cast<void**>(desc + 0x40);			// pHelper
	if (!helper)
		return instance;
	typedef void* (__fastcall* GetProxied_t)(void*, void*);
	return (*reinterpret_cast<GetProxied_t**>(helper))[0](helper, instance);
}

static bool GetFloatArg(HSQUIRRELVM v, SQInteger index, float& out)
{
	const SQObject* obj = StackGet(v, index);
	if (!obj)
		return false;
	const unsigned int raw = obj->type & kRtMask;
	if (raw == kRtFloat)
		out = obj->fFloat;
	else if (raw == kRtInteger)
		out = static_cast<float>(obj->nInteger);
	else
		return false;
	return true;
}

static bool GetIntArg(HSQUIRRELVM v, SQInteger index, int& out)
{
	const SQObject* obj = StackGet(v, index);
	if (!obj)
		return false;
	const unsigned int raw = obj->type & kRtMask;
	if (raw == kRtInteger)
		out = obj->nInteger;
	else if (raw == kRtFloat)
		out = static_cast<int>(obj->fFloat);
	else
		return false;
	return true;
}

static void PushFloatArray(HSQUIRRELVM v, const std::vector<float>& values)
{
	sq_newarray(v, 0);
	for (float value : values) {
		sq_pushfloat(v, value);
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

static bool IsFakeClient(uintptr_t player)
{
	return (*reinterpret_cast<unsigned int*>(player + kPlayerFlagsOffset) & kFlFakeClient) != 0;
}

//=============================================================================
// Bot input (BotSetInput/BotPressButtons -> written into the bot's usercmd)
//=============================================================================
namespace BotUserCmd {
	constexpr size_t kWorldViewAngles = 0x0C;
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
	WriteVector(userCmd + BotUserCmd::kLocalViewAngles, input.pitch, input.yaw, 0.0f);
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
	sq_pushinteger(v, network ? network->nodecount : 0);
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

static ScriptFunctionBinding MakeReg(const char* name, SQFUNCTION fn, const char* typeMask, int nparams, const char* ret, const char* args, const char* help)
{
	ScriptFunctionBinding r;
	memset(&r, 0, sizeof(r));
	r.scriptName = r.function = name;
	r.description = help;
	r.typeMask = typeMask;
	r.paramsCheck = nparams;
	r.returnTypeText = ret;
	r.parametersText = args;
	r.returnType = 0;	// FIELD_VOID
	r.binding = &RawFunctionThunk;
	r.pFunction = reinterpret_cast<void*>(fn);
	r.flagsBits = kSfRawFunc;
	return r;
}

// The VM keeps the binding pointers, so they live for the whole process.
static ScriptFunctionBinding g_serverRegs[] = {
	MakeReg("PilotBotsPing", Script_PilotBotsPing, ".", 1, "string", "", "pilotbots.dll status"),
	MakeReg("PilotBotsLog", Script_PilotBotsLog, ".s", 2, "void", "string text", "Append a line to pilotbots.log"),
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

//=============================================================================
// Console variables used by the bot scripts and the private match menu
//=============================================================================
constexpr int FCVAR_GAMEDLL = 1 << 2;
constexpr int FCVAR_HIDDEN = 1 << 4;

// TFO ConVar (0x98 bytes): ConCommandBase part, then IConVar part.
namespace CV {
	constexpr size_t kSize = 0x98;
	constexpr size_t kNext = 0x08;
	constexpr size_t kRegistered = 0x10;
	constexpr size_t kName = 0x18;
	constexpr size_t kHelp = 0x20;
	constexpr size_t kFlags = 0x28;
	constexpr size_t kServerDLLScope = 0x30;
	constexpr size_t kParent = 0x40;
	constexpr size_t kDefault = 0x48;
	constexpr size_t kString = 0x50;
	constexpr size_t kStringLength = 0x58;
	constexpr size_t kFloat = 0x60;
	constexpr size_t kInt = 0x64;
	constexpr size_t kHasMin = 0x68;
	constexpr size_t kMin = 0x6C;
	constexpr size_t kHasMax = 0x70;
	constexpr size_t kMax = 0x74;
	constexpr size_t kCallbacks = 0x78;	// CUtlVector, 0x20 bytes
}

// CCvar (vstdlib "VEngineCvar007") vtable slots.
constexpr int kCvarRegisterConCommand = 11;
constexpr int kCvarFindVar = 17;

template <typename T> static T& At(void* base, size_t offset)
{
	return *reinterpret_cast<T*>(static_cast<unsigned char*>(base) + offset);
}

static void RegisterConVars()
{
	static bool done;
	if (done)
		return;
	done = true;

	HMODULE vstdlib = GetModuleHandleA("vstdlib.dll");
	typedef void* (*CreateInterfaceFn)(const char*, int*);
	auto createInterface = vstdlib ? reinterpret_cast<CreateInterfaceFn>(GetProcAddress(vstdlib, "CreateInterface")) : nullptr;
	void* cvar = createInterface ? createInterface("VEngineCvar007", nullptr) : nullptr;
	if (!cvar) {
		Log("convars: ICvar not available");
		return;
	}
	void** vt = *reinterpret_cast<void***>(cvar);
	auto findVar = reinterpret_cast<void* (__fastcall*)(void*, const char*)>(vt[kCvarFindVar]);
	auto registerCommand = reinterpret_cast<void (__fastcall*)(void*, void*)>(vt[kCvarRegisterConCommand]);

	void* model = findVar(cvar, "developer");
	if (!model) {
		Log("convars: 'developer' not found, can't clone a ConVar");
		return;
	}

	struct Def { const char* name; const char* value; int flags; const char* help; };
	static const Def defs[] = {
		{ "pm_bot_count", "0", FCVAR_HIDDEN, "Private match: number of pilot bots (0-10). Managed by script" },
		{ "pm_bot_lethality", "0", FCVAR_HIDDEN, "Private match: pilot bot lethality setting index. Managed by script" },
		{ "delta_bot_fill_target", "0", FCVAR_GAMEDLL, "Fill the match with script-driven bots until humans + bots reach this count (0 = off). Managed by script" },
		{ "delta_bot_difficulty", "1", FCVAR_GAMEDLL, "Bot skill from 0 (easy) to 3 (hard). Managed by script" },
	};
	const HANDLE heap = GetProcessHeap();
	int created = 0;
	for (const Def& def : defs) {
		if (findVar(cvar, def.name))
			continue;
		void* cv = HeapAlloc(heap, HEAP_ZERO_MEMORY, CV::kSize);
		const size_t len = strlen(def.value) + 1;
		char* value = static_cast<char*>(HeapAlloc(heap, 0, len));
		if (!cv || !value)
			break;
		memcpy(cv, model, CV::kSize);	// both vtables
		memcpy(value, def.value, len);
		At<void*>(cv, CV::kNext) = nullptr;
		At<bool>(cv, CV::kRegistered) = false;
		At<const char*>(cv, CV::kName) = def.name;
		At<const char*>(cv, CV::kHelp) = def.help;
		At<int>(cv, CV::kFlags) = def.flags;
		At<void*>(cv, CV::kServerDLLScope) = nullptr;
		At<void*>(cv, CV::kParent) = cv;
		At<const char*>(cv, CV::kDefault) = def.value;
		At<char*>(cv, CV::kString) = value;
		At<intptr_t>(cv, CV::kStringLength) = static_cast<intptr_t>(len);
		At<float>(cv, CV::kFloat) = static_cast<float>(atof(def.value));
		At<int>(cv, CV::kInt) = atoi(def.value);
		At<bool>(cv, CV::kHasMin) = false;
		At<float>(cv, CV::kMin) = 0.0f;
		At<bool>(cv, CV::kHasMax) = false;
		At<float>(cv, CV::kMax) = 0.0f;
		memset(static_cast<unsigned char*>(cv) + CV::kCallbacks, 0, 0x20);
		registerCommand(cvar, cv);
		At<void*>(cv, CV::kServerDLLScope) = nullptr;	// same as R1Delta's accessor: visible to every scope
		created++;
	}
	Log("convars: %d registered", created);
}

//=============================================================================
// Hooks
//=============================================================================
static bool HookOne(const char* name, uintptr_t target, void* detour, void** original)
{
	MH_STATUS s = MH_CreateHook(reinterpret_cast<void*>(target), detour, original);
	if (s == MH_OK)
		s = MH_EnableHook(reinterpret_cast<void*>(target));
	Log("hook %s: %s (%d)", name, s == MH_OK ? "ok" : "FAILED", s);
	return s == MH_OK;
}

static bool s_serverHooked;

// RunCommand and ChangeTeam, once R1Delta has hooked them (it does when server_local.dll loads).
static void InstallServerHooks()
{
	if (s_serverHooked)
		return;
	g_server = reinterpret_cast<uintptr_t>(GetModuleHandleA("server_local.dll"));
	if (!g_server)
		return;
	const uintptr_t runCommand = g_server + kPlayerMoveRunCommand;
	const uintptr_t changeTeam = g_server + kChangeTeam;
	if (!IsHooked(runCommand) || !IsHooked(changeTeam)) {
		Log("server_local.dll: R1Delta's RunCommand/ChangeTeam hooks not found; bot hooks NOT installed");
		return;
	}
	if (!Matches(g_server + kClientFullyConnected, kSigClientFullyConnected, sizeof(kSigClientFullyConnected))) {
		Log("server_local.dll bytes do not match; bot hooks NOT installed");
		return;
	}
	s_serverHooked = true;
	bool ok = HookOne("RunCommand", runCommand, reinterpret_cast<void*>(&Hook_PlayerMoveRunCommand), reinterpret_cast<void**>(&g_runCommandOriginal));
	ok = HookOne("ChangeTeam", changeTeam, reinterpret_cast<void*>(&Hook_ChangeTeam), reinterpret_cast<void**>(&g_changeTeamOriginal)) && ok;
	s_lateHooksOk = ok;
}

static void RemoveServerHooks()
{
	if (!s_serverHooked)
		return;
	MH_RemoveHook(reinterpret_cast<void*>(g_server + kPlayerMoveRunCommand));
	MH_RemoveHook(reinterpret_cast<void*>(g_server + kChangeTeam));
	g_runCommandOriginal = nullptr;
	g_changeTeamOriginal = nullptr;
	s_serverHooked = false;
	s_lateHooksOk = false;
	g_server = 0;
	Log("server_local.dll unloaded; bot hooks removed");
}

typedef void* (__fastcall* CreateVM_t)(void* manager, int language, int context, float initialTime);
static CreateVM_t g_createVMOriginal;

static void* __fastcall Hook_CreateVM(void* manager, int language, int context, float initialTime)
{
	void* vm = g_createVMOriginal(manager, language, context, initialTime);
	RegisterConVars();
	if (!vm || context != 0)	// 0 = server VM
		return vm;
	InstallServerHooks();

	// CSquirrelVM::RegisterFunction. The root script runs after CreateVM returns.
	typedef void (__fastcall* RegisterFunction_t)(void*, ScriptFunctionBinding*);
	auto registerFunction = (*reinterpret_cast<RegisterFunction_t**>(vm))[kVMRegisterFunctionSlot];
	for (ScriptFunctionBinding& r : g_serverRegs)
		registerFunction(vm, &r);
	Log("CreateVM: server VM %p, %d natives registered", vm, (int)(sizeof(g_serverRegs) / sizeof(g_serverRegs[0])));
	return vm;
}

static void InstallLauncherHooks()
{
	static bool done;
	if (done)
		return;
	g_launcher = reinterpret_cast<uintptr_t>(GetModuleHandleA("launcher.dll"));
	if (!g_launcher || !IsHooked(g_launcher + kCreateVM))
		return;	// not loaded, or R1Delta has not hooked CreateVM yet: try again on the next module load
	done = true;

	if (!Matches(g_launcher + kSqPushString, kSigSqPushString, sizeof(kSigSqPushString))
		|| !Matches(g_launcher + kSqPushFloat, kSigSqPushFloat, sizeof(kSigSqPushFloat))) {
		Log("launcher.dll bytes do not match (unknown build); doing nothing");
		return;
	}
	sq_getstring = reinterpret_cast<decltype(sq_getstring)>(g_launcher + kSqGetString);
	sq_pushstring = reinterpret_cast<decltype(sq_pushstring)>(g_launcher + kSqPushString);
	sq_pushinteger = reinterpret_cast<decltype(sq_pushinteger)>(g_launcher + kSqPushInteger);
	sq_pushfloat = reinterpret_cast<decltype(sq_pushfloat)>(g_launcher + kSqPushFloat);
	sq_newarray = reinterpret_cast<decltype(sq_newarray)>(g_launcher + kSqNewArray);
	sq_arrayappend = reinterpret_cast<decltype(sq_arrayappend)>(g_launcher + kSqArrayAppend);
	sq_throwerror = reinterpret_cast<decltype(sq_throwerror)>(g_launcher + kSqThrowError);

	MH_STATUS s = MH_Initialize();
	if (s != MH_OK && s != MH_ERROR_ALREADY_INITIALIZED) {
		Log("MH_Initialize failed: %d", s);
		return;
	}
	HookOne("CreateVM", g_launcher + kCreateVM, reinterpret_cast<void*>(&Hook_CreateVM), reinterpret_cast<void**>(&g_createVMOriginal));
}

//=============================================================================
// Loader notifications. Registered after R1Delta's, so for each module R1Delta's hooks are in.
//=============================================================================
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
	if (!data || !data->BaseDllName || !data->BaseDllName->Buffer)
		return;
	if (reason == 1) {	// loaded
		InstallLauncherHooks();
		if (g_createVMOriginal && NameIs(data->BaseDllName, L"server_local.dll"))
			InstallServerHooks();
	}
	else if (reason == 2 && NameIs(data->BaseDllName, L"server_local.dll")) {
		RemoveServerHooks();
	}
}

extern "C" __declspec(dllexport) int PilotBots_Init()
{
	// Exported so the import entry the installer adds to nmcogame64.dll has something to bind to.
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
		auto reg = reinterpret_cast<LdrRegisterDllNotification_t>(
			GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "LdrRegisterDllNotification"));
		if (reg)
			reg(0, &OnDllNotification, nullptr, &g_notifyCookie);
	}
	return TRUE;
}
