// Just enough of Unreal's types, on the standard library, to compile the mod's own GOMGPlaces.cpp, GOMGStore.cpp, GOMGRowText.h
// and GOMGStoreTest.cpp outside the engine (run.mjs); world_shim.h adds a made-up world to it for the doggos. Not a copy of Unreal: only what those files call, written from its public
// documentation. Where the engine has a quirk the mod can trip over, it is kept: FString compares without case.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdarg>
#include <cwctype>
#include <fstream>
#include <functional>
#include <limits>
#include <locale.h>
#include <map>
#include <memory>
#include <sstream>
#include <string>
#include <type_traits>
#include <unordered_map>
#include <vector>

typedef wchar_t TCHAR;
typedef uint8_t uint8; typedef uint16_t uint16; typedef uint32_t uint32; typedef uint64_t uint64;
typedef int8_t int8; typedef int16_t int16; typedef int32_t int32; typedef int64_t int64;
#define TEXT_(x) L##x
#define TEXT(x) TEXT_(x)
#define UE_ARRAY_COUNT(a) (sizeof(a) / sizeof((a)[0]))
#define ANSI_TO_TCHAR(s) (std::wstring((s), (s) + std::char_traits<char>::length(s)).c_str())
#define WITH_DEV_AUTOMATION_TESTS 1
#define check(x) do { if (!(x)) { std::fwprintf(stderr, L"check failed: %hs\n", #x); std::abort(); } } while (0)
constexpr int32 INDEX_NONE = -1;
template <class T> std::remove_reference_t<T>&& MoveTemp(T&& V) { return static_cast<std::remove_reference_t<T>&&>(V); }
template <class T> T&& Forward(std::remove_reference_t<T>& V) { return static_cast<T&&>(V); }
template <class F> using TFunctionRef = std::function<F>;
template <class F> using TFunction = std::function<F>;

namespace ESearchCase { enum Type { CaseSensitive, IgnoreCase }; }

#define PI (3.1415926535897932)
struct FMath
{
	static double Atan2(double Y, double X) { return std::atan2(Y, X); }
	static double RadiansToDegrees(double R) { return R * 180.0 / 3.14159265358979323846; }
	static double Cos(double V) { return std::cos(V); }
	static double Sin(double V) { return std::sin(V); }
	static double DegreesToRadians(double V) { return V * (PI / 180.0); }
	static int32 RoundToInt(double V) { return (int32)std::floor(V + 0.5); }
	static double RoundToDouble(double V) { return std::floor(V + 0.5); }
	template <class T> static T Abs(T V) { return V < 0 ? -V : V; }
	template <class A, class B, class C> static A Clamp(A V, B Lo, C Hi) { return V < (A)Lo ? (A)Lo : V > (A)Hi ? (A)Hi : V; }
	template <class T> static T Min(T A, T B) { return A < B ? A : B; }
	template <class T> static T Max(T A, T B) { return A > B ? A : B; }
};

struct FChar { static bool IsWhitespace(TCHAR C) { return std::iswspace(C) != 0 || C == 0xA0 || C == 0x3000; } };
struct FCString
{
	static int32 Strcmp(const TCHAR* A, const TCHAR* B) { return std::wcscmp(A, B); }
	static int32 Strlen(const TCHAR* A) { return (int32)std::wcslen(A); }
	static int32 Atoi(const TCHAR* A) { return (int32)std::wcstol(A, nullptr, 10); }
};

template <class T> class TArray
{
public:
	std::vector<T> V;
	TArray() {}
	TArray(std::initializer_list<T> L) : V(L) {}
	int32 Num() const { return (int32)V.size(); }
	bool IsEmpty() const { return V.empty(); }
	bool IsValidIndex(int32 i) const { return i >= 0 && i < Num(); }
	T& operator[](int32 i) { check(IsValidIndex(i)); return V[i]; }
	const T& operator[](int32 i) const { check(IsValidIndex(i)); return V[i]; }
	int32 Add(const T& X) { V.push_back(X); return Num() - 1; }
	int32 Add(T&& X) { V.push_back(std::move(X)); return Num() - 1; }
	int32 AddUnique(const T& X) { for (int32 i = 0; i < Num(); ++i) if (V[i] == X) return i; return Add(X); }
	T& AddDefaulted_GetRef() { V.emplace_back(); return V.back(); }
	void Insert(const T& X, int32 At) { V.insert(V.begin() + At, X); }
	void RemoveAt(int32 At) { V.erase(V.begin() + At); }
	template <class P> int32 RemoveAll(P Pred) { const size_t N = V.size(); V.erase(std::remove_if(V.begin(), V.end(), Pred), V.end()); return (int32)(N - V.size()); }
	void SetNum(int32 N) { V.resize(N); }
	void Append(const TArray& O) { V.insert(V.end(), O.V.begin(), O.V.end()); }
	void Reserve(int32 N) { V.reserve(N); }
	void Reset() { V.clear(); }
	bool Contains(const T& X) const { for (const T& Y : V) if (Y == X) return true; return false; }
	template <class P> bool ContainsByPredicate(P Pred) const { for (const T& Y : V) if (Pred(Y)) return true; return false; }
	void Sort() { std::sort(V.begin(), V.end()); }
	template <class P> void StableSort(P Pred) { std::stable_sort(V.begin(), V.end(), Pred); }
	void SetNumZeroed(int32 N) { V.assign(N, T()); }
	bool operator==(const TArray& O) const { return V == O.V; }
	auto begin() { return V.begin(); } auto end() { return V.end(); }
	auto begin() const { return V.begin(); } auto end() const { return V.end(); }
};

class FString
{
public:
	std::wstring S;
	FString() {}
	FString(const TCHAR* P) : S(P ? P : L"") {}
	FString(const std::wstring& P) : S(P) {}
	FString(int32 N, const TCHAR* P) : S(P, N) {}
	const TCHAR* operator*() const { return S.c_str(); }
	int32 Len() const { return (int32)S.size(); }
	bool IsEmpty() const { return S.empty(); }
	void Reset() { S.clear(); }
	void Reserve(int32) {}
	void AppendChar(TCHAR C) { S.push_back(C); }
	const TCHAR& operator[](int32 i) const { check(i >= 0 && i < Len()); return S[i]; }
	FString Mid(int32 A, int32 N = INT32_MAX) const { return A >= Len() ? FString() : FString(S.substr(A, N)); }
	FString Left(int32 N) const { return FString(S.substr(0, N)); }
	FString ToLower() const { FString O(*this); for (TCHAR& C : O.S) if (C >= L'A' && C <= L'Z') C += 32; return O; }   // Unreal's: A to Z only (Misc/Char.h)
	FString TrimEnd() const { FString O(*this); while (O.Len() && FChar::IsWhitespace(O.S.back())) O.S.pop_back(); return O; }
	FString TrimStart() const { size_t i = 0; while (i < S.size() && FChar::IsWhitespace(S[i])) ++i; return FString(S.substr(i)); }
	FString TrimStartAndEnd() const { return TrimStart().TrimEnd(); }
	void TrimStartAndEndInline() { *this = TrimStartAndEnd(); }
	bool Equals(const FString& O, ESearchCase::Type C = ESearchCase::CaseSensitive) const { return C == ESearchCase::CaseSensitive ? S == O.S : ToLower().S == O.ToLower().S; }
	int32 Compare(const FString& O, ESearchCase::Type C = ESearchCase::CaseSensitive) const { const int R = C == ESearchCase::CaseSensitive ? S.compare(O.S) : ToLower().S.compare(O.ToLower().S); return R < 0 ? -1 : R > 0; }
	bool StartsWith(const FString& P) const { return Len() >= P.Len() && Left(P.Len()).Equals(P, ESearchCase::IgnoreCase); }
	int32 Find(const FString& P) const { const size_t At = ToLower().S.find(P.ToLower().S); return At == std::wstring::npos ? INDEX_NONE : (int32)At; }
	bool FindLastChar(TCHAR C, int32& At) const { const size_t P = S.rfind(C); At = P == std::wstring::npos ? INDEX_NONE : (int32)P; return At != INDEX_NONE; }
	bool Contains(const FString& P) const { return Find(P) != INDEX_NONE; }
	bool Split(const FString& At, FString* L, FString* R) const { const int32 i = Find(At); if (i < 0) return false; const FString A = Left(i), B = Mid(i + At.Len()); *L = A; *R = B; return true; }
	bool IsNumeric() const { if (S.empty()) return false; for (size_t i = 0; i < S.size(); ++i) if (!std::iswdigit(S[i]) && !(i == 0 && (S[i] == L'-' || S[i] == L'+')) && S[i] != L'.') return false; return true; }
	int32 ParseIntoArray(TArray<FString>& Out, const TCHAR* Delim) const;
	static FString ChrN(int32 N, TCHAR C) { return FString(std::wstring(N, C)); }
	static FString Printf(const TCHAR* F, ...) { wchar_t B[2048]; va_list A; va_start(A, F); std::vswprintf(B, 2048, F, A); va_end(A); return FString(B); }
	FString& operator+=(const FString& O) { S += O.S; return *this; }
	bool operator==(const FString& O) const { return Equals(O, ESearchCase::IgnoreCase); }   // Unreal's own rule
	bool operator!=(const FString& O) const { return !(*this == O); }
	bool operator==(const TCHAR* O) const { return *this == FString(O); }
	bool operator<(const FString& O) const { return ToLower().S < O.ToLower().S; }
	auto begin() const { return S.begin(); } auto end() const { return S.end(); }
};
inline FString operator+(const FString& A, const FString& B) { return FString(A.S + B.S); }
inline FString operator+(const FString& A, const TCHAR* B) { return FString(A.S + B); }
inline FString operator+(const TCHAR* A, const FString& B) { return FString(A + B.S); }
inline FString operator/(const FString& A, const TCHAR* B) { return FString(A.S + L"/" + B); }
inline FString operator/(const FString& A, const FString& B) { return FString(A.S + L"/" + B.S); }
inline int32 FString::ParseIntoArray(TArray<FString>& Out, const TCHAR* Delim) const
{
	Out.Reset(); size_t At = 0; const std::wstring D(Delim);
	while (true) { const size_t E = S.find(D, At); const std::wstring P = S.substr(At, E == std::wstring::npos ? E : E - At); if (!P.empty()) Out.Add(FString(P)); if (E == std::wstring::npos) break; At = E + D.size(); }
	return Out.Num();
}

template <class K, class T> struct TPair { K Key; T Value; };
template <class K, class T> class TMap
{
public:
	std::vector<TPair<K, T>> V;
	T* Find(const K& Key) { for (auto& P : V) if (P.Key == Key) return &P.Value; return nullptr; }
	const T* Find(const K& Key) const { return const_cast<TMap*>(this)->Find(Key); }
	bool Contains(const K& Key) const { return Find(Key) != nullptr; }
	T& Add(const K& Key) { return Add(Key, T()); }
	T& Add(const K& Key, const T& Val) { if (T* F = Find(Key)) { *F = Val; return *F; } V.push_back({ Key, Val }); return V.back().Value; }
	T& FindOrAdd(const K& Key) { if (T* F = Find(Key)) return *F; return Add(Key); }
	T FindRef(const K& Key) const { const T* F = Find(Key); return F ? *F : T(); }
	T& operator[](const K& Key) { T* F = Find(Key); check(F); return *F; }
	const T& operator[](const K& Key) const { const T* F = Find(Key); check(F); return *F; }
	int32 Remove(const K& Key) { for (size_t i = 0; i < V.size(); ++i) if (V[i].Key == Key) { V.erase(V.begin() + i); return 1; } return 0; }
	int32 Num() const { return (int32)V.size(); }
	void Reset() { V.clear(); }
	void GetKeys(TArray<K>& Out) const { for (const auto& P : V) Out.Add(P.Key); }
	auto begin() { return V.begin(); } auto end() { return V.end(); }
	auto begin() const { return V.begin(); } auto end() const { return V.end(); }
};
// the places' id index and the class cache are looked up thousands of times: FString keys hash here, without case, as Unreal's do
template <class T> class TMap<FString, T>
{
public:
	std::vector<TPair<FString, T>> V;
	std::unordered_map<std::wstring, size_t> I;
	T* Find(const FString& Key) { auto It = I.find(Key.ToLower().S); return It == I.end() ? nullptr : &V[It->second].Value; }
	const T* Find(const FString& Key) const { return const_cast<TMap*>(this)->Find(Key); }
	bool Contains(const FString& Key) const { return Find(Key) != nullptr; }
	T& Add(const FString& Key) { return Add(Key, T()); }
	T& Add(const FString& Key, const T& Val) { if (T* F = Find(Key)) { *F = Val; return *F; } I[Key.ToLower().S] = V.size(); V.push_back({ Key, Val }); return V.back().Value; }
	T& FindOrAdd(const FString& Key) { if (T* F = Find(Key)) return *F; return Add(Key); }
	T& FindOrAdd(const FString& Key, const T& Val) { if (T* F = Find(Key)) return *F; return Add(Key, Val); }
	T FindRef(const FString& Key) const { const T* F = Find(Key); return F ? *F : T(); }
	T& operator[](const FString& Key) { T* F = Find(Key); check(F); return *F; }
	const T& operator[](const FString& Key) const { const T* F = Find(Key); check(F); return *F; }
	int32 Remove(const FString& Key) { if (!Contains(Key)) return 0; std::vector<TPair<FString, T>> O; O.swap(V); I.clear(); for (auto& P : O) if (!(P.Key == Key)) Add(P.Key, P.Value); return 1; }
	int32 Num() const { return (int32)V.size(); }
	void Reset() { V.clear(); I.clear(); }
	void GetKeys(TArray<FString>& Out) const { for (const auto& P : V) Out.Add(P.Key); }
	auto begin() { return V.begin(); } auto end() { return V.end(); }
	auto begin() const { return V.begin(); } auto end() const { return V.end(); }
};
template <class K> class TSet
{
public:
	TMap<K, bool> M;
	void Add(const K& X) { if (!M.Contains(X)) M.Add(X, true); }
	bool Contains(const K& X) const { return M.Contains(X); }
	int32 Remove(const K& X) { return M.Remove(X); }
	int32 Num() const { return M.Num(); }
	void Reset() { M.Reset(); }
	TArray<K> Array() const { TArray<K> O; M.GetKeys(O); return O; }
	void Append(const TSet& O) { for (const auto& P : O.M) Add(P.Key); }
};

struct FRotator { double Pitch = 0, Yaw = 0, Roll = 0; FRotator() {} FRotator(double P, double Y, double R) : Pitch(P), Yaw(Y), Roll(R) {} };
struct FVector
{
	double X, Y, Z;
	FVector GetSafeNormal2D() const { const double L = std::hypot(X, Y); return L < 1e-8 ? FVector(0, 0, 0) : FVector(X / L, Y / L, 0); }
	FRotator Rotation() const { return FRotator(std::atan2(Z, std::hypot(X, Y)) * 180.0 / PI, std::atan2(Y, X) * 180.0 / PI, 0); }
	FString ToCompactString() const { return FString::Printf(TEXT("V(X=%.2f, Y=%.2f, Z=%.2f)"), X, Y, Z); }
	FVector() {}
	FVector(double A, double B, double C) : X(A), Y(B), Z(C) {}
	static const FVector ZeroVector;
	static double Dist2D(const FVector& A, const FVector& B) { return std::hypot(A.X - B.X, A.Y - B.Y); }
	static double Dist(const FVector& A, const FVector& B) { return std::sqrt((A.X - B.X) * (A.X - B.X) + (A.Y - B.Y) * (A.Y - B.Y) + (A.Z - B.Z) * (A.Z - B.Z)); }
	FVector operator+(const FVector& O) const { return FVector(X + O.X, Y + O.Y, Z + O.Z); }
	FVector operator-(const FVector& O) const { return FVector(X - O.X, Y - O.Y, Z - O.Z); }
	FVector operator*(double K) const { return FVector(X * K, Y * K, Z * K); }
	bool ContainsNaN() const { return !std::isfinite(X) || !std::isfinite(Y) || !std::isfinite(Z); }
	bool Equals(const FVector& O, double T = 1e-4) const { return std::fabs(X - O.X) <= T && std::fabs(Y - O.Y) <= T && std::fabs(Z - O.Z) <= T; }
};
inline const FVector FVector::ZeroVector = FVector(0, 0, 0);
struct FGuid { uint32 A, B, C, D; FGuid(uint32 a, uint32 b, uint32 c, uint32 d) : A(a), B(b), C(c), D(d) {} };

struct FNumberFormattingOptions { int32 MaximumFractionalDigits = 3; };
class FText
{
public:
	FString S;
	FText() {}
	static FText GetEmpty() { return FText(); }
	static FText FromString(const FString& X) { FText T; T.S = X; return T; }
	const FString& ToString() const { return S; }
	bool IsEmpty() const { return S.IsEmpty(); }
	FText ToLower() const { static _locale_t L = _create_locale(LC_CTYPE, "en-US"); FText O(*this); for (TCHAR& C : O.S.S) C = (TCHAR)_towlower_l(C, L); return O; }   // every alphabet, as ICU does
	static FText AsNumber(int32 V) { return FromString(FString(std::to_wstring(V))); }
	static FText AsNumber(double V, const FNumberFormattingOptions*) { wchar_t B[64]; std::swprintf(B, 64, L"%.1f", V); std::wstring W(B); if (W.size() > 2 && W.substr(W.size() - 2) == L".0") W.resize(W.size() - 2); return FromString(FString(W)); }
	template <class... A> static FText Format(const FText& F, const A&... Args)
	{
		const FString In[] = { Str(Args)... };
		std::wstring O; const std::wstring& P = F.S.S;
		for (size_t i = 0; i < P.size(); ++i)
			if (P[i] == L'{' && i + 2 < P.size() && P[i + 2] == L'}') { O += In[P[i + 1] - L'0'].S; i += 2; } else O += P[i];
		return FromString(FString(O));
	}
	static FText Join(const FText& D, const TArray<FText>& A) { std::wstring O; for (int32 i = 0; i < A.Num(); ++i) O += (i ? D.S.S : L"") + A[i].S.S; return FromString(FString(O)); }
private:
	static FString Str(const FText& T) { return T.S; }
	static FString Str(int32 V) { return FString(std::to_wstring(V)); }
};

template <class T> using TSharedPtrBase = std::shared_ptr<T>;
template <class T> class TSharedPtr
{
public:
	std::shared_ptr<T> P;
	TSharedPtr() {}
	TSharedPtr(std::nullptr_t) {}
	template <class U, class = std::enable_if_t<std::is_convertible_v<U*, T*>>> TSharedPtr(const std::shared_ptr<U>& O) : P(O) {}
	template <class U, class = std::enable_if_t<std::is_convertible_v<U*, T*>>> TSharedPtr(const TSharedPtr<U>& O) : P(O.P) {}
	bool IsValid() const { return (bool)P; }
	T* operator->() const { return P.get(); }
	T& operator*() const { return *P; }
	T* Get() const { return P.get(); }
};
template <class T> using TSharedRef = TSharedPtr<T>;
template <class T, class... A> TSharedPtr<T> MakeShared(A&&... Args) { return TSharedPtr<T>(std::make_shared<T>(std::forward<A>(Args)...)); }

// ── JSON, as much as the places file uses ──
class FJsonObject;
class FJsonValue
{
public:
	enum EKind { Null, Bool, Number, Str, Array, Object } K = Null;
	bool B = false; double N = 0; FString S; TArray<TSharedPtr<FJsonValue>> A; TSharedPtr<FJsonObject> O;
	virtual ~FJsonValue() {}
	bool TryGetObject(const TSharedPtr<FJsonObject>*& Out) const { Out = &O; return K == Object; }
	bool TryGetString(FString& Out) const { if (K == Str) { Out = S; return true; } if (K == Number) { Out = FString::Printf(TEXT("%g"), N); return true; } if (K == Bool) { Out = B ? TEXT("true") : TEXT("false"); return true; } return false; }
	bool TryGetArray(const TArray<TSharedPtr<FJsonValue>>*& Out) const { Out = &A; return K == Array; }
	double AsNumber() const { return K == Number ? N : 0; }
};
class FJsonObject
{
public:
	TMap<FString, TSharedPtr<FJsonValue>> Values;
	TSharedPtr<FJsonValue> Get(const FString& F) const { return Values.FindRef(F); }
	void Put(const FString& F, FJsonValue::EKind K, std::function<void(FJsonValue&)> Fill) { TSharedPtr<FJsonValue> V = MakeShared<FJsonValue>(); V->K = K; Fill(*V); Values.Add(F, V); }
	void SetNumberField(const FString& F, double X) { Put(F, FJsonValue::Number, [&](FJsonValue& V) { V.N = X; }); }
	void SetStringField(const FString& F, const FString& X) { Put(F, FJsonValue::Str, [&](FJsonValue& V) { V.S = X; }); }
	void SetBoolField(const FString& F, bool X) { Put(F, FJsonValue::Bool, [&](FJsonValue& V) { V.B = X; }); }
	void SetArrayField(const FString& F, const TArray<TSharedPtr<FJsonValue>>& X) { Put(F, FJsonValue::Array, [&](FJsonValue& V) { V.A = X; }); }
	void SetObjectField(const FString& F, const TSharedPtr<FJsonObject>& X) { Put(F, FJsonValue::Object, [&](FJsonValue& V) { V.O = X; }); }
	bool TryGetNumberField(const FString& F, double& X) const
	{
		const auto V = Get(F); if (!V.IsValid()) return false;
		if (V->K == FJsonValue::Number) { X = V->N; return true; }
		if (V->K == FJsonValue::Str && V->S.IsNumeric()) { X = std::wcstod(*V->S, nullptr); return true; }   // Unreal reads a number in quotes
		return false;
	}
	bool TryGetStringField(const FString& F, FString& X) const { const auto V = Get(F); return V.IsValid() && V->TryGetString(X); }
	bool TryGetBoolField(const FString& F, bool& X) const { const auto V = Get(F); if (!V.IsValid() || V->K != FJsonValue::Bool) return false; X = V->B; return true; }
	bool TryGetArrayField(const FString& F, const TArray<TSharedPtr<FJsonValue>>*& X) const { const auto* V = Values.Find(F); if (!V || !V->IsValid() || (*V)->K != FJsonValue::Array) return false; X = &(*V)->A; return true; }
	bool TryGetObjectField(const FString& F, const TSharedPtr<FJsonObject>*& X) const { const auto* V = Values.Find(F); if (!V || !V->IsValid() || (*V)->K != FJsonValue::Object) return false; X = &(*V)->O; return true; }
};
class FJsonValueString : public FJsonValue { public: FJsonValueString(const FString& X) { K = Str; S = X; } };
class FJsonValueNumber : public FJsonValue { public: FJsonValueNumber(double X) { K = Number; N = X; } };
class FJsonValueObject : public FJsonValue { public: FJsonValueObject(const TSharedPtr<FJsonObject>& X) { K = Object; O = X; } };

struct FJsonIn { std::wstring T; };
template <class C = TCHAR> struct TJsonReaderFactory { static TSharedPtr<FJsonIn> Create(const FString& T) { auto R = MakeShared<FJsonIn>(); R->T = T.S; return R; } };
template <class C = TCHAR> struct TJsonWriter { FString* Out; };
template <class C = TCHAR> struct TJsonWriterFactory { static TSharedPtr<TJsonWriter<C>> Create(FString* Out) { auto R = MakeShared<TJsonWriter<C>>(); R->Out = Out; return R; } };
struct FJsonSerializer
{
	struct In
	{
		const std::wstring& T; size_t P = 0; bool bBad = false;
		void Ws() { while (P < T.size() && std::iswspace(T[P])) ++P; }
		bool Eat(wchar_t C) { Ws(); if (P < T.size() && T[P] == C) { ++P; return true; } return false; }
		FString Quoted()
		{
			std::wstring O; if (!Eat(L'"')) { bBad = true; return FString(); }
			while (P < T.size() && T[P] != L'"')
			{
				wchar_t C = T[P++];
				if (C == L'\\' && P < T.size()) { C = T[P++]; if (C == L'n') C = L'\n'; else if (C == L't') C = L'\t'; else if (C == L'r') C = L'\r'; else if (C == L'u') { C = (wchar_t)std::wcstoul(T.substr(P, 4).c_str(), nullptr, 16); P += 4; } }
				O.push_back(C);
			}
			if (P >= T.size()) bBad = true; else ++P;
			return FString(O);
		}
		TSharedPtr<FJsonValue> Value()
		{
			auto V = MakeShared<FJsonValue>(); Ws();
			if (P >= T.size()) { bBad = true; return V; }
			if (T[P] == L'{') { V->K = FJsonValue::Object; V->O = Obj(); }
			else if (T[P] == L'[') { ++P; V->K = FJsonValue::Array; if (!Eat(L']')) { do V->A.Add(Value()); while (!bBad && Eat(L',')); if (!Eat(L']')) bBad = true; } }
			else if (T[P] == L'"') { V->K = FJsonValue::Str; V->S = Quoted(); }
			else if (T.compare(P, 4, L"true") == 0) { V->K = FJsonValue::Bool; V->B = true; P += 4; }
			else if (T.compare(P, 5, L"false") == 0) { V->K = FJsonValue::Bool; P += 5; }
			else if (T.compare(P, 4, L"null") == 0) P += 4;
			else { wchar_t* E; V->K = FJsonValue::Number; V->N = std::wcstod(T.c_str() + P, &E); if (E == T.c_str() + P) bBad = true; P = E - T.c_str(); }
			return V;
		}
		TSharedPtr<FJsonObject> Obj()
		{
			auto O = MakeShared<FJsonObject>(); if (!Eat(L'{')) { bBad = true; return O; }
			if (Eat(L'}')) return O;
			do { Ws(); const FString K = Quoted(); if (!Eat(L':')) { bBad = true; break; } O->Values.Add(K, Value()); } while (!bBad && Eat(L','));
			if (!Eat(L'}')) bBad = true;
			return O;
		}
	};
	static bool Deserialize(const TSharedPtr<FJsonIn>& R, TSharedPtr<FJsonObject>& Out) { In I{ R->T }; Out = I.Obj(); if (I.bBad) Out = nullptr; return !I.bBad; }
	static void W(std::wstring& O, const TSharedPtr<FJsonValue>& V)
	{
		if (!V.IsValid()) { O += L"null"; return; }
		switch (V->K)
		{
		case FJsonValue::Null: O += L"null"; break;
		case FJsonValue::Bool: O += V->B ? L"true" : L"false"; break;
		case FJsonValue::Number: { wchar_t B[64]; std::swprintf(B, 64, L"%.17g", V->N); O += B; break; }
		case FJsonValue::Str: Q(O, V->S); break;
		case FJsonValue::Array: O += L"["; for (int32 i = 0; i < V->A.Num(); ++i) { if (i) O += L","; W(O, V->A[i]); } O += L"]"; break;
		case FJsonValue::Object: WO(O, V->O); break;
		}
	}
	static void Q(std::wstring& O, const FString& S) { O += L'"'; for (wchar_t C : S) { if (C == L'"' || C == L'\\') O += L'\\'; O += C; } O += L'"'; }
	static void WO(std::wstring& O, const TSharedPtr<FJsonObject>& V) { O += L"{"; bool f = true; for (const auto& P : V->Values) { if (!f) O += L","; f = false; Q(O, P.Key); O += L":"; W(O, P.Value); } O += L"}"; }
	static bool Serialize(const TSharedPtr<FJsonObject>& V, const TSharedPtr<TJsonWriter<>>& Wr) { std::wstring O; WO(O, V); *Wr->Out = FString(O); return true; }
};

// ── files: an in-memory disk, so a test can damage a file or play 1.1.1 ──
inline std::map<std::wstring, std::wstring>& Disk() { static std::map<std::wstring, std::wstring> D; return D; }
enum ECopyResult { COPY_OK, COPY_Fail };
struct IFileManager
{
	static IFileManager& Get() { static IFileManager F; return F; }
	bool FileExists(const TCHAR* P) { return Disk().count(P) != 0; }
	bool Move(const TCHAR* To, const TCHAR* From, bool = true, bool = true) { if (!FileExists(From)) return false; Disk()[To] = Disk()[From]; Disk().erase(From); return true; }
	ECopyResult Copy(const TCHAR* To, const TCHAR* From) { if (!FileExists(From)) return COPY_Fail; Disk()[To] = Disk()[From]; return COPY_OK; }
};
struct FFileHelper
{
	enum class EEncodingOptions { AutoDetect, ForceUTF8WithoutBOM };
	static bool LoadFileToString(FString& Out, const TCHAR* P) { auto It = Disk().find(P); if (It == Disk().end()) return false; Out = FString(It->second); return true; }
	static bool SaveStringToFile(const FString& T, const TCHAR* P, EEncodingOptions = EEncodingOptions::AutoDetect) { Disk()[P] = T.S; return true; }
};
struct FPaths
{
	static FString ProjectSavedDir() { return TEXT("Saved"); }
	static FString GetPath(const FString& P) { int32 i; return P.FindLastChar(TEXT('/'), i) ? P.Left(i) : FString(); }
	static FString GetCleanFilename(const FString& P) { int32 i; return P.FindLastChar(TEXT('/'), i) ? P.Mid(i + 1) : P; }
};
struct FDateTime { static FDateTime Now() { return FDateTime(); } FString ToString(const TCHAR*) const { return TEXT("20261213-170000"); } };
#define UE_LOG(Cat, Level, Format, ...) do { if (GShimLog) { std::fwprintf(stderr, L"      log: " Format L"\n", ##__VA_ARGS__); } } while (0)
inline bool GShimLog = false;

struct FKey
{
	FString N;
	FKey() {}
	FKey(const TCHAR* S) : N(S) {}
	bool IsValid() const;
	FString ToString() const { return N; }
	FText GetDisplayName() const { return FText::FromString(N); }
	bool operator==(const FKey& O) const { return N == O.N; }
	bool operator!=(const FKey& O) const { return !(N == O.N); }
};
struct EKeys
{
#define GOMG_KEYS(X) X(F6) X(F7) X(F8) X(F9) X(F10) X(Insert) X(Enter) X(Up) X(Down) X(Left) X(Right) X(PageUp) X(PageDown) X(Home) X(End) X(Tab) X(BackSpace) X(Delete) X(SpaceBar) X(A) X(Escape)
#define X(K) static inline const FKey K{ TEXT(#K) };
	GOMG_KEYS(X)
#undef X
};
inline bool FKey::IsValid() const
{
#define X(K) if (N == TEXT(#K)) return true;
	GOMG_KEYS(X)
#undef X
	return false;
}

// ── the game's classes: a path, and its name in the language the test is in (names.tsv) ──
struct FGameText
{
	std::map<std::wstring, std::map<std::wstring, std::wstring>> Names;   // language → class path or "namespace::key" → text
	std::wstring Lang = L"en-US";
	const std::wstring* Find(const std::wstring& K) const { auto L = Names.find(Lang); if (L == Names.end()) return nullptr; auto N = L->second.find(K); return N == L->second.end() ? nullptr : &N->second; }
};
inline FGameText& Game() { static FGameText G; return G; }
struct FName { FString S; FName() {} FName(const TCHAR* T) : S(T) {} FName(const FString& T) : S(T) {} bool operator==(const FName& O) const { return S == O.S; } };
struct UClass;
struct UObject
{
	bool bGone = false;                                          // destroyed: a weak pointer to it is empty
	virtual ~UObject() {}
	virtual FText DisplayName() const { return FText(); }        // its mDisplayName, where a class has one
};
struct UClass : UObject
{
	FString Path;
	UClass* Super = nullptr;
	UObject* Default = nullptr;                                  // none given: the class stands in for its own default object
	UObject* GetDefaultObject() const { return Default ? Default : const_cast<UClass*>(this); }
	UClass* GetSuperClass() const { return Super; }
	FName GetFName() const { return FName(Path); }
	virtual FText DisplayName() const override;
};
inline bool GClassesLoad = true;   // false: the game can't give any class (the starter project), and those it gave are unloaded
template <class T> struct TWeakObjectPtr { T* P = nullptr; TWeakObjectPtr() {} TWeakObjectPtr(T* X) : P(X) {} T* Get() const { return GClassesLoad && P && !P->bGone ? P : nullptr; } };
template <class T> T* LoadObject(UObject*, const TCHAR* Path)
{
	static std::map<std::wstring, std::unique_ptr<UClass>> C;
	if (!GClassesLoad) return nullptr;
	const bool bKnown = Game().Find(Path) != nullptr || std::wcsstr(Path, L"BP_ResourceNode") != nullptr;
	if (!bKnown) return nullptr;
	auto& P = C[Path]; if (!P) { P = std::make_unique<UClass>(); P->Path = Path; }
	return P.get();
}
inline FText NameOfClass(const UClass* C) { const std::wstring* N = C ? Game().Find(C->Path.S) : nullptr; return N ? FText::FromString(FString(*N)) : FText(); }
inline FText UClass::DisplayName() const { return NameOfClass(this); }
struct UFGItemDescriptor { static FText GetItemName(UClass* C) { return NameOfClass(C); } };
struct UFGSchematic { static FText GetSchematicDisplayName(UClass* C) { return NameOfClass(C); } };
struct FPurityByte { int32 V; int32 GetValue() const { return V; } };
struct FPurityTextPair { FPurityByte Purity; FText Text; };
struct FTextProperty { FText GetPropertyValue_InContainer(const UObject* O) const { return O->DisplayName(); } };
struct FArrayProperty
{
	template <class T> const T* ContainerPtrToValuePtr(const UObject*) const
	{
		static T A; A.Reset();
		for (int32 k = 0; k < 3; ++k) { const std::wstring* N = Game().Find(L"purity" + std::to_wstring(k)); A.Add(FPurityTextPair{ { k }, N ? FText::FromString(FString(*N)) : FText() }); }
		return &A;
	}
};
template <class P> const P* FindFProperty(const UClass*, const TCHAR*) { static P X; return &X; }
struct FCultureShim { FString GetTwoLetterISOLanguageName() const { const std::wstring& L = Game().Lang; return FString(L.substr(0, L.find(L'-'))); } FString GetName() const { return FString(Game().Lang); } };
struct FInternationalization { static FInternationalization& Get() { static FInternationalization I; return I; } TSharedPtr<FCultureShim> GetCurrentLanguage() const { return MakeShared<FCultureShim>(); } };
struct FTextKey { FString K; FTextKey(const TCHAR* S) : K(S) {} };
struct FTextLocalizationManager
{
	static FTextLocalizationManager& Get() { static FTextLocalizationManager M; return M; }
	TSharedPtr<FString> FindDisplayString(const FTextKey& N, const FTextKey& K) const { const std::wstring* T = Game().Find(N.K.S + L"::" + K.K.S); return T ? MakeShared<FString>(*T) : TSharedPtr<FString>(); }
};

// ── Unreal's automation test, enough to run GOMGStoreTest.cpp as it is ──
struct FAutomationTestBase
{
	int32 Fails = 0, Checks = 0;
	void Bad(const TCHAR* W) { ++Fails; std::fwprintf(stdout, L"  FAIL %s\n", W); }
	bool TestTrue(const TCHAR* W, bool B) { ++Checks; if (!B) Bad(W); return B; }
	bool TestFalse(const TCHAR* W, bool B) { return TestTrue(W, !B); }
	template <class A, class B> bool TestEqual(const TCHAR* W, const A& X, const B& Y) { return TestTrue(W, X == Y); }
	virtual bool RunTest(const FString&) = 0;
	virtual ~FAutomationTestBase() {}
};
#define IMPLEMENT_SIMPLE_AUTOMATION_TEST(Cls, Name, Flags) struct Cls : FAutomationTestBase { bool RunTest(const FString&) override; };
