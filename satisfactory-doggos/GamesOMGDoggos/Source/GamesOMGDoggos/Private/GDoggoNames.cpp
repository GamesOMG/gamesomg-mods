#include "GDoggoNames.h"

#include "Internationalization/Culture.h"
#include "Internationalization/Internationalization.h"
#include "Internationalization/TextLocalizationManager.h"
#include "UObject/UnrealType.h"

#include "GDoggoRegions.inl"

namespace
{
	// weak: leaving a world can unload a Blueprint class, so it's looked up again when it's gone
	TMap<FString, TWeakObjectPtr<UClass>> GClassCache;
	TSet<FString> GClassMissing;

	UClass* LoadClassCached(const TCHAR* Path)
	{
		if (const TWeakObjectPtr<UClass>* Found = GClassCache.Find(Path))
			if (UClass* Cached = Found->Get()) return Cached;
		if (GClassMissing.Contains(Path)) return nullptr;
		UClass* Cls = LoadObject<UClass>(nullptr, Path);
		if (!Cls) { GClassMissing.Add(Path); return nullptr; }
		GClassCache.Add(Path, Cls);
		return Cls;
	}
}

namespace GDoggoNames
{
	int32 Num() { return UE_ARRAY_COUNT(GDOGGO_POINTS); }
	const FGDoggoRegionPoint& Get(int32 Index) { return GDOGGO_POINTS[Index]; }
	FVector LocationOf(int32 Index) { const FGDoggoRegionPoint& P = GDOGGO_POINTS[Index]; return FVector(P.X, P.Y, 0); }

	FText GameText(const TCHAR* Namespace, const TCHAR* Key, const TCHAR* English)
	{
		if (FString(FInternationalization::Get().GetCurrentLanguage()->GetTwoLetterISOLanguageName()) != TEXT("en"))
		{
			const auto Found = FTextLocalizationManager::Get().FindDisplayString(FTextKey(Namespace), FTextKey(Key));
			if (Found.IsValid() && !Found->IsEmpty()) return FText::FromString(*Found);
		}
		return FText::FromString(English);
	}

	FText RegionName(int32 Region)
	{
		if (Region < 0 || Region >= (int32)UE_ARRAY_COUNT(GDOGGO_REGIONS)) return FText();
		const FGDoggoRegionDef& R = GDOGGO_REGIONS[Region];
		const UClass* Cls = LoadClassCached(R.AreaClass);
		const FTextProperty* P = Cls ? FindFProperty<FTextProperty>(Cls, TEXT("mDisplayName")) : nullptr;
		const FText Name = P ? P->GetPropertyValue_InContainer(Cls->GetDefaultObject()) : FText();
		return Name.IsEmpty() ? FText::FromString(R.English) : Name;
	}

	FString Clean(const FString& In, int32 Max)
	{
		FString Out;
		Out.Reserve(In.Len());
		bool bSpace = false;
		for (const TCHAR C : In)
		{
			if (FChar::IsWhitespace(C) || C < 32) { bSpace = !Out.IsEmpty(); continue; }
			if (bSpace) { Out.AppendChar(TEXT(' ')); bSpace = false; }
			Out.AppendChar(C);
		}
		if (Out.Len() > Max)
		{
			int32 Cut = Max;
			if (Out[Cut - 1] >= 0xD800 && Out[Cut - 1] <= 0xDBFF) --Cut;   // never half a letter (a UTF-16 pair)
			Out = Out.Left(Cut).TrimEnd();
		}
		return Out;
	}
}
