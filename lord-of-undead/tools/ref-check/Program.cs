// ref-check: does every type, method and field this DLL refers to exist in these assemblies? Reads files, runs nothing.
//   dotnet run -c Release --project tools/ref-check -- <the mod's dll> <folder> [<folder> ...]
//   dotnet run -c Release --project tools/ref-check -- --type <full type name> <folder> [...]      prints one type
// Folders for this mod: .deps/interop .deps/bepinex/BepInEx/core .deps/bepinex/dotnet
// After a game update: make that build's interop (tools/interop-gen), then run this on the RELEASED dll. "0 missing" means
// the game still has everything the mod calls; it says nothing about what those calls do.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Mono.Cecil;

if (args.Length < 2) { Console.Error.WriteLine("usage: ref-check <dll> <folder> [...]  |  --type <name> <folder> [...]"); return 2; }
bool show = args[0] == "--type";
string what = show ? args[1] : args[0];
var folders = args.Skip(show ? 2 : 1).ToArray();
var res = new DefaultAssemblyResolver();
foreach (var d in res.GetSearchDirectories()) res.RemoveSearchDirectory(d);
foreach (var f in folders) { if (!Directory.Exists(f)) { Console.Error.WriteLine("no folder " + f); return 2; } res.AddSearchDirectory(f); }
var rp = new ReaderParameters { AssemblyResolver = res };

if (show)
{
    int hits = 0;
    foreach (var f in folders.SelectMany(f => Directory.GetFiles(f, "*.dll")))
    {
        ModuleDefinition m;
        try { m = ModuleDefinition.ReadModule(f, rp); } catch (BadImageFormatException) { continue; }
        foreach (var t in m.GetTypes().Where(t => t.FullName == what))
        {
            hits++;
            Console.WriteLine(Path.GetFileName(f) + ": " + t.FullName + " : " + t.BaseType?.FullName);
            foreach (var p in t.Properties) Console.WriteLine("  prop   " + p.PropertyType.Name + " " + p.Name + (p.GetMethod != null ? " get" : "") + (p.SetMethod != null ? " set" : ""));
            foreach (var x in t.Fields.Where(x => !x.Name.StartsWith("Native"))) Console.WriteLine("  field  " + x.FieldType.Name + " " + x.Name);
            foreach (var x in t.Methods.Where(x => !x.IsGetter && !x.IsSetter)) Console.WriteLine("  method " + x.ReturnType.Name + " " + x.Name + "(" + string.Join(", ", x.Parameters.Select(p => p.ParameterType.Name + " " + p.Name)) + ")");
        }
    }
    return hits > 0 ? 0 : 1;
}

var dll = ModuleDefinition.ReadModule(what, rp);
int types = 0, members = 0;
var missing = new List<string>();
var byAsm = new SortedDictionary<string, int>();
foreach (var t in dll.GetTypeReferences())
{
    types++;
    string scope = t.Scope?.Name ?? "?";
    byAsm[scope] = (byAsm.TryGetValue(scope, out int n) ? n : 0) + 1;
    TypeDefinition d = null;
    try { d = t.Resolve(); } catch (AssemblyResolutionException) { }
    if (d == null) missing.Add("type " + t.FullName + " in " + scope);
}
foreach (var r in dll.GetMemberReferences())
{
    members++;
    object d = null;
    try { d = r is MethodReference mr ? mr.Resolve() : r is FieldReference fr ? fr.Resolve() : r; } catch (AssemblyResolutionException) { }
    if (d == null) missing.Add("member " + r.FullName);
}
Console.WriteLine(Path.GetFileName(what) + ": " + types + " types and " + members + " members referred to, " + missing.Count + " missing");
foreach (var k in byAsm) Console.WriteLine("  " + k.Key + ": " + k.Value + " types");
foreach (var m in missing) Console.WriteLine("MISSING " + m);
return missing.Count == 0 ? 0 : 1;
