using UnrealBuildTool;

public class GamesOMGTeleport : ModuleRules
{
	public GamesOMGTeleport(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		CppStandard = CppStandardVersion.Cpp20;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core", "CoreUObject", "Engine", "DeveloperSettings", "PhysicsCore", "InputCore", "EnhancedInput",
			"GeometryCollectionEngine", "AnimGraphRuntime", "AssetRegistry", "NavigationSystem", "AIModule",
			"GameplayTasks", "SlateCore", "Slate", "UMG", "RenderCore", "CinematicCamera", "Foliage", "NetCore",
			"GameplayTags", "Json", "JsonUtilities", "ApplicationCore", "Projects", "ImageWrapper",
			"DummyHeaders", "FactoryGame", "SML"
		});

		// 1 only for our own survey server (Private/GOMGSurvey.cpp): a released build doesn't have it
		PublicDefinitions.Add("GOMG_SURVEY=0");

		if (Target.Type == TargetRules.TargetType.Editor)
		{
			PublicDependencyModuleNames.Add("AnimGraph");
		}
	}
}
