// GamesOMG Teleport 0.3.5: the game builds this version was tested on and built for, in one place (Help's About line and
// Copy diagnostics). RELEASE.md: after the in-game sitting on the release build, TestedOn becomes that build; until then it
// says only what has run in game. BuiltFor names the Magnetaris build the pocket rule (Pockets.cs) was last read from
// (26763323's rule is kept for that build: PocketScan.Rule picks it from the game's own code).
namespace GamesOMG.PlanetCrafterTeleport
{
    internal static class Builds
    {
        public const string TestedOn = "27285103 (v2.208)";
        public const string BuiltFor = "27285103 (v2.208, Magnetaris Patch #1)";
        public const string Line = "tested in game on build " + TestedOn + "; built for " + BuiltFor;
    }
}
