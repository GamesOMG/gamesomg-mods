# The game's language class, only what the mod's checks use: the running language (scripts/core/loc.gd, build 27245245).
class_name Loc
extends RefCounted

const LOCALES: Array[String] = ["en", "ru", "es", "zh_CN", "zh_TW", "pt_BR", "ja", "ko", "de", "fr", "it", "tr", "pl"]


static func apply(locale: String) -> void:
	TranslationServer.set_locale(locale if locale in LOCALES else "en")
