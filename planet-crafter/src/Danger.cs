// GamesOMG Teleport 0.3.6: places where standing at the landing costs health. The game's DamageZone takes a fixed bite out of your
// 100 health every second and a half, whatever you wear, and health doesn't grow back by itself: lava and liquid magnetar 10,
// hot lava rock 5, Prime's toxic water 10. The place stays in the list and the trip runs; its row and the bar for the picked place
// say what it is and how long you have. The packs carry it per landing: kind * 10 + when.
// No Unity here: the tests read every pack with it.
using System;

namespace GamesOMG.PlanetCrafterTeleport
{
    internal static class Danger
    {
        public const int Lava = 1, LavaRock = 2, Magnetar = 3, ToxicWater = 4;
        public const int Always = 0, UntilTerraformed = 1, WithTerraforming = 2;   // the zone is there: all along, early on, later on
        private static readonly string[] Ids = { null, "lava", "rock", "magnetar", "toxic" };
        private static readonly string[] Whens = { "", "early.", "late." };

        // a code this version knows, else an error: a pack with a danger nobody is told about must not load quietly
        public static int Known(int code)
        {
            int kind = code / 10, when = code % 10;
            if (code == 0) return 0;
            if (kind < 1 || kind >= Ids.Length || when < 0 || when >= Whens.Length) throw new FormatException("unknown danger " + code);
            return code;
        }

        // how long full health lasts: the first bite comes at once, then one every `every` seconds (a half goes to the even second)
        public static int Seconds(float bite, float every, float health = 100) =>
            bite <= 0 || every <= 0 ? 0 : (int)Math.Round((Math.Ceiling(health / bite) - 1) * every);
        public static int SecondsOf(int code) => code / 10 == LavaRock ? Seconds(5, 1.5f) : Seconds(10, 1.5f);

        // the row's short line and the bar's whole one
        public static string Row(int code) => code == 0 ? null : L.T("danger.row." + Whens[code % 10] + Ids[code / 10], SecondsOf(code));
        public static string Bar(int code) => code == 0 ? null : L.T("danger.bar." + Whens[code % 10] + Ids[code / 10], SecondsOf(code));
        // on arrival, from the zone the game has there right now
        public static string Here(float bite, float every) => L.T("danger.here", Seconds(bite, every));
    }
}
