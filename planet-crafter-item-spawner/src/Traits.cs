// GamesOMG Item Spawner 0.5.0 (2026-12-26, a Nexus player who never got species 5-9 or 11 in 50 tries; Jason "Build it"): one tile
// per exact genetic trait. Unity-free, so the tests run it as it ships; Catalog.cs reads the game's own lists and hands them here.
//   · why: a new GeneticTrait item is filled by the game itself with a random trait out of the ones it puts in crates
//     (WorldObjectsHandler.CreateNewWorldObject → GetRandomGeneticTraitWithRarity, build 27444506): species 1-4 only, and never a
//     Color A or Color B. No number of tries gives the rest.
//   · the traits are every planet's own list (PlanetData.availableGeneticTraits), the same trait once: a new planet's join by itself
//   · the name is the game's word for the kind and the number the game shows on it ("Species 5"); a species also says its animal,
//     out of the game's name for that animal's effigy ("Animal Effigy : Muthus"). A colour has no number in the game, so it gets
//     the one in its own data's name (GeneticTraitColorA3), and the tile shows the colour itself
using System;
using System.Globalization;

namespace GamesOMG.PlanetCrafterSpawn
{
    internal static class Traits
    {
        public const string IdStart = "GeneticTrait/";

        // which effigy is a species' animal (AnimalList's prefabs against the effigies' models, build 27444506): the same number,
        // but for 7 (the crab, effigy 8) and 8 (the rabbit, effigy 7). A species a later build adds shows its number alone.
        public static string EffigyId(int species)
        {
            if (species < 1 || species > 11) return null;
            int n = species == 7 ? 8 : species == 8 ? 7 : species;
            return "AnimalEffigie" + n.ToString(CultureInfo.InvariantCulture);
        }

        // "Animal Effigy : Muthus" → "Muthus"; the game writes the colon full width in Chinese and Japanese. No colon: no name.
        public static string Animal(string effigyName)
        {
            if (string.IsNullOrEmpty(effigyName)) return "";
            int at = Math.Max(effigyName.LastIndexOf(':'), effigyName.LastIndexOf('：'));
            return at < 0 ? "" : effigyName.Substring(at + 1).Trim();
        }

        // the number at the end of a data name: "GeneticTraitPatternColor10" → 10, none → 0
        public static int NumberIn(string dataName)
        {
            string s = dataName ?? "";
            int i = s.Length;
            while (i > 0 && s[i - 1] >= '0' && s[i - 1] <= '9') i--;
            return i < s.Length && int.TryParse(s.Substring(i), NumberStyles.None, CultureInfo.InvariantCulture, out int n) ? n : 0;
        }

        // the tile's own id (Recent keeps it): the kind, then the number, or the colour for a kind told apart by colour. No comma:
        // the Recent setting is split at them
        public static string Id(string kind, int value, int rgb)
            => IdStart + kind + "/" + (value != 0 ? value.ToString(CultureInfo.InvariantCulture) : "#" + rgb.ToString("X6", CultureInfo.InvariantCulture));

        public static string Name(string kind, int number, string animal)
            => kind + " " + number.ToString(CultureInfo.InvariantCulture) + (string.IsNullOrEmpty(animal) ? "" : " (" + animal + ")");

        // kindId "ColorA"; kindName / kindEnglish the game's words for it; itemName / itemEnglish its name for the item ("Genetic
        // trait"), so a search for that brings up every tile
        public static ItemEntry Entry(string id, string kindId, int number, string kindName, string kindEnglish, string animal, string animalEnglish,
            string itemName, string itemEnglish, int order, object group = null)
        {
            kindName = string.IsNullOrEmpty(kindName) ? kindId : kindName;
            kindEnglish = string.IsNullOrEmpty(kindEnglish) ? kindName : kindEnglish;
            var e = ItemEntry.Make(id, Name(kindName, number, animal), Name(kindEnglish, number, animalEnglish), order, group);
            e.Trait = true;
            // the colour's hex never matches a search: the words do
            e.FoldId = Search.Fold(Search.SplitId(kindId) + " " + itemEnglish + " " + itemName);
            // browsing and search: Species 2 before Species 10, whatever their animals are called
            e.SortLength = kindName.Length + 3;
            e.SortName = Search.Fold(kindName) + " " + number.ToString("000", CultureInfo.InvariantCulture);
            return e;
        }
    }
}
