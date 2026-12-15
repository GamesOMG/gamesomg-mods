// What the offline tests share: counting what failed, the game's font (how wide each letter draws, how a text wraps), and reading
// the game's names in every language. tests.cpp and doggo_tests.cpp include it.
#pragma once
#include "ue_shim.h"

#include <set>

namespace
{
	int32 Fails = 0, Checks = 0;
	std::map<std::wstring, int32> Seen;   // the same failure over thousands of rows: the first few, then a count
	void Fail(const std::wstring& What, const FString& Where)
	{
		++Fails;
		if (++Seen[What] <= 3) std::fwprintf(stdout, L"  FAIL %s: %s\n", What.c_str(), *Where);
	}
	bool Ok(bool b, const wchar_t* What, const FString& Where = FString()) { ++Checks; if (!b) Fail(What, Where); return b; }

	// ── the game's font: how wide each letter draws at the panel's two row sizes, rounded up to the wider of hinted and unhinted ──
	std::unordered_map<uint32, std::pair<float, float>> Wide;   // code point → at 12 px, at 15 px
	std::set<uint32> NoWidth;
	std::vector<uint32> Points(const std::wstring& S)
	{
		std::vector<uint32> O;
		for (size_t i = 0; i < S.size(); ++i)
		{
			uint32 C = S[i];
			if (C >= 0xD800 && C < 0xDC00 && i + 1 < S.size()) C = 0x10000 + ((C - 0xD800) << 10) + (S[++i] - 0xDC00);
			O.push_back(C);
		}
		return O;
	}
	float One(uint32 C, bool bBig) { auto W = Wide.find(C); if (W == Wide.end()) { NoWidth.insert(C); return bBig ? 15.f : 12.f; } return bBig ? W->second.second : W->second.first; }
	float Measure(const FString& S, bool bBig) { float T = 0; for (uint32 C : Points(S.S)) T += One(C, bBig); return T; }
	float Small(const FString& S) { return Measure(S, false); }
	float Big(const FString& S) { return Measure(S, true); }

	bool Breaks(uint32 C) { return C == ' ' || (C >= 0x2E80 && C < 0xFB00) || (C >= 0x0E00 && C < 0x0E80) || C >= 0x20000; }   // CJK and Thai break between letters
	/** How many lines a text takes in a width, the way the panel wraps it: at spaces, else (AllowPerCharacterWrapping) anywhere */
	int32 LinesIn(const FString& S, float Max, bool bBig)
	{
		const std::vector<uint32> P = Points(S.S);
		int32 Lines = 1; float X = 0, Word = 0;
		for (size_t i = 0; i < P.size(); ++i)
		{
			const float W = One(P[i], bBig) * GOMGRows::Slack;
			if (P[i] == ' ') { X += Word + W; Word = 0; if (X > Max) { ++Lines; X = 0; } continue; }
			if (Breaks(P[i])) { X += Word; Word = 0; if (X + W > Max) { ++Lines; X = 0; } X += W; continue; }
			Word += W;
			if (X > 0 && X + Word > Max) { ++Lines; X = 0; }
			if (Word > Max) { ++Lines; Word = W; }
		}
		return Lines;
	}

	bool ReadTsv(const char* Names, const char* Widths)
	{
		auto Slurp = [](const char* P, std::wstring& Out)
		{
			std::ifstream F(P, std::ios::binary);
			if (!F) return false;
			const std::string B((std::istreambuf_iterator<char>(F)), {});
			for (size_t i = 0; i < B.size();)
			{
				const unsigned char C = B[i];
				const int N = C < 0x80 ? 1 : C < 0xE0 ? 2 : C < 0xF0 ? 3 : 4;
				uint32 U = N == 1 ? C : C & (0xFF >> (N + 1));
				for (int k = 1; k < N; ++k) U = (U << 6) | (B[i + k] & 0x3F);
				i += N;
				if (U >= 0x10000) { U -= 0x10000; Out += (wchar_t)(0xD800 + (U >> 10)); Out += (wchar_t)(0xDC00 + (U & 0x3FF)); } else Out += (wchar_t)U;
			}
			return true;
		};
		std::wstring N, W, Line, Lang;
		std::map<std::wstring, std::wstring> Keys;
		if (!Slurp(Names, N) || !Slurp(Widths, W)) return false;
		std::wistringstream A(N), B(W);
		while (std::getline(A, Line))
		{
			if (!Line.empty() && Line.back() == L'\r') Line.pop_back();
			if (Line.empty() || Line[0] == L'#') continue;
			const size_t T = Line.find(L'\t');
			if (T == std::wstring::npos) { Lang = Line; Game().Names[Lang]; continue; }
			if (Line[0] == L'=') Keys[Line.substr(1, T - 1)] = Line.substr(T + 1);
			else
			{
				std::wstring Name = Line.substr(T + 1);   // a line break inside a name is written \r\n in the file
				for (const auto& E : { std::pair<std::wstring, wchar_t>(L"\\r", L'\r'), std::pair<std::wstring, wchar_t>(L"\\n", L'\n') })
					for (size_t K; (K = Name.find(E.first)) != std::wstring::npos;) Name.replace(K, 2, 1, E.second);
				Game().Names[Lang][Keys[Line.substr(0, T)]] = Name;
			}
		}
		while (std::getline(B, Line))
		{
			if (Line.empty() || Line[0] == L'#') continue;
			uint32 C; float S, L;
			if (std::swscanf(Line.c_str(), L"%u\t%f\t%f", &C, &S, &L) == 3) Wide[C] = { S, L };
		}
		return Game().Names.size() > 1 && Wide.size() > 100;
	}
}
