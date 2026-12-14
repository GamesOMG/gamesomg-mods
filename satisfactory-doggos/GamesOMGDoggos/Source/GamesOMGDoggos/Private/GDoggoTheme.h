// Doggo Recall for Satisfactory: how the window looks: GamesOMG Teleport's colours, sizes, mark and icons, and the game's own
// font. Font(Px) takes pixels at 1080p; Slate's sizes are points at 96 DPI.
#pragma once

#include "CoreMinimal.h"
#include "Fonts/SlateFontInfo.h"
#include "Styling/SlateBrush.h"

// Planet Crafter's Icon enum, in its order (one 64 px square each in icons.png)
enum class EGDoggoIcon : uint8
{
	Check, ChevronRight, ChevronDown, Star, StarFilled, Gear, Close, Return, Clipboard, Save, Map, Trash, Search, Undo,
	Pencil, Go, Clock, Warn, Found, Pad, Keyboard, Folder, Help, Count
};

namespace GDoggoTheme
{
	FLinearColor Hex(uint32 Rgb, float A = 1.f);
	FLinearColor Alpha(const FLinearColor& C, float A);

	extern const FLinearColor Orange, Blue, Ink, Muted, Faint, Panel, Surface, Raised, Line, Good, Bad, BadText, Note, OrangeHover, OnOrange;

	/** The game's font at Planet Crafter's pixel size (12.5 px there draws 12.5 px here) */
	FSlateFontInfo Font(float Px, bool bBold = false);

	/** A rounded plate, cached: the same colour and radius give the same brush */
	const FSlateBrush* Plate(const FLinearColor& Fill, float Radius);
	/** A rounded outline with a clear middle (the blue focus ring) */
	const FSlateBrush* Ring(const FLinearColor& Colour, float Width, float Radius);
	/** A rounded plate with an outline */
	const FSlateBrush* PlateLined(const FLinearColor& Fill, float Radius, const FLinearColor& Outline, float Width);
	const FSlateBrush* None();

	/** The gear-G mark, and one icon from the sheet (white: tint it with the SImage's colour) */
	const FSlateBrush* Mark();
	const FSlateBrush* Icon(EGDoggoIcon Which);

	/** How wide a line of text draws in this font, in layout units (for the row's meta line, which drops parts that don't fit) */
	float Measure(const FString& Text, const FSlateFontInfo& Font);
}
