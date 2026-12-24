// Compatibility addon fingerprints, shared by pilotbots.dll (UpdateCompatAddons) and PilotBotsSetupHelper
// (--match, used by the installer): the lists in installer/payload/POCompat/*.sha1 hold "path|sha1" lines.
#pragma once

#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

struct Sha1 {
	uint32_t h[5] = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 };
	uint8_t block[64];
	size_t used = 0;
	uint64_t bits = 0;

	static uint32_t Rol(uint32_t v, int n) { return (v << n) | (v >> (32 - n)); }
	void Compress()
	{
		uint32_t w[80];
		for (int i = 0; i < 16; i++)
			w[i] = (uint32_t)block[i * 4] << 24 | (uint32_t)block[i * 4 + 1] << 16 | (uint32_t)block[i * 4 + 2] << 8 | block[i * 4 + 3];
		for (int i = 16; i < 80; i++)
			w[i] = Rol(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
		uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
		for (int i = 0; i < 80; i++) {
			uint32_t f, k;
			if (i < 20) { f = (b & c) | (~b & d); k = 0x5A827999; }
			else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
			else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
			else { f = b ^ c ^ d; k = 0xCA62C1D6; }
			uint32_t t = Rol(a, 5) + f + e + k + w[i];
			e = d; d = c; c = Rol(b, 30); b = a; a = t;
		}
		h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
	}
	void Update(const void* data, size_t len)
	{
		const uint8_t* p = static_cast<const uint8_t*>(data);
		bits += (uint64_t)len * 8;
		while (len--) {
			block[used++] = *p++;
			if (used == 64) { Compress(); used = 0; }
		}
	}
	std::string Hex()
	{
		uint64_t total = bits;
		uint8_t pad = 0x80;
		Update(&pad, 1);
		pad = 0;
		while (used != 56)
			Update(&pad, 1);
		for (int i = 7; i >= 0; i--) {
			uint8_t b = (uint8_t)(total >> (i * 8));
			Update(&b, 1);
		}
		char out[41];
		for (int i = 0; i < 5; i++)
			sprintf_s(out + i * 8, 9, "%08x", h[i]);
		return out;
	}
};

static bool ReadWholeFile(const std::wstring& path, std::string& out)
{
	HANDLE f = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (f == INVALID_HANDLE_VALUE)
		return false;
	LARGE_INTEGER size;
	bool ok = GetFileSizeEx(f, &size) && size.QuadPart < (256LL << 20);
	if (ok) {
		out.resize((size_t)size.QuadPart);
		DWORD got = 0;
		ok = out.empty() || (ReadFile(f, &out[0], (DWORD)out.size(), &got, nullptr) && got == out.size());
	}
	CloseHandle(f);
	return ok;
}

// SHA-1 of the file's content with CRLF line ends read as LF: an addon downloaded as a GitHub ZIP and the same
// addon checked out with git (core.autocrlf) give the same fingerprint. A CR as the file's last byte is left out
// too: converted to CRLF, a file that ends without a line break ends in a lone CR (Frontier Overhaul's
// cl_main_hud.nut and _loadout_shared.nut), and the same FO with LF line ends must match.
// installer/compat/build_compat.py hashes the same way.
static bool FileSha1(const std::wstring& path, std::string& hex)
{
	std::string data;
	if (!ReadWholeFile(path, data))
		return false;
	std::string text;
	text.reserve(data.size());
	for (size_t i = 0; i < data.size(); i++)
		if (!(data[i] == '\r' && (i + 1 == data.size() || data[i + 1] == '\n')))
			text += data[i];
	Sha1 sha;
	sha.Update(text.data(), text.size());
	hex = sha.Hex();
	return true;
}

static std::wstring Widen(const std::string& s)
{
	std::wstring w;
	int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0);
	if (n > 0) {
		w.resize(n);
		MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), &w[0], n);
	}
	return w;
}

static std::vector<std::string> SplitLines(const std::string& data)
{
	std::vector<std::string> lines;
	size_t start = 0;
	while (start < data.size()) {
		size_t end = data.find('\n', start);
		if (end == std::string::npos)
			end = data.size();
		std::string line = data.substr(start, end - start);
		if (!line.empty() && line.back() == '\r')
			line.pop_back();
		lines.push_back(line);
		start = end + 1;
	}
	return lines;
}

static std::string Trim(const std::string& s)
{
	size_t a = s.find_first_not_of(" \t\r\n");
	if (a == std::string::npos)
		return std::string();
	return s.substr(a, s.find_last_not_of(" \t\r\n") - a + 1);
}

static bool SameText(const std::string& a, const std::string& b)
{
	return a.size() == b.size() && _strnicmp(a.c_str(), b.c_str(), a.size()) == 0;
}

// Each "path|sha1" line of the list: the file is in dir with that content. count = number of lines.
static bool MatchesFingerprint(const std::wstring& listFile, const std::wstring& dir, size_t& count)
{
	count = 0;
	std::string data;
	if (!ReadWholeFile(listFile, data))
		return false;
	bool ok = true;
	for (const std::string& line : SplitLines(data)) {
		size_t p = line.find('|');
		if (p == std::string::npos)
			continue;
		count++;
		std::string hex;
		if (!ok)
			continue;
		if (!FileSha1(dir + Widen(line.substr(0, p)), hex) || !SameText(hex, Trim(line.substr(p + 1))))
			ok = false;
	}
	return ok;
}
