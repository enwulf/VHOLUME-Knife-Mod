// Game modules and table rows are copied unchanged, the mod's are appended after them.
// IDs and name indices are only unique within one compiler run, so the mod gets new ones.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

// Parser of PrecompiledScript.Cache.
public class ScriptCache
{
    public class Function { public string Name; public int Code, Words, Hash; }
    public class Module
    {
        public string Name;
        public int Start, End;
        public List<Function> Functions = new List<Function>();
        public List<string> Classes = new List<string>();
        public List<int> FunctionIds = new List<int>(); // Offsets
    }
    public class Row { public ulong Key; public string Name; public int Start, End; }

    public const int Types = 0, TypeIds = 1, Functions = 2, FunctionIds = 3, Globals = 4, Names = 5, Properties = 6;

    // Instruction length in 32-bit words by opcode, 0 = invalid.
    public const string OpcodeWords =
        "1321111332122222221111111111111111111111222222231122222222111321" +
        "4311211221132232221131131111111131321222222222222222222222222222" +
        "2233333341122222222222222222111122222222222221131321222233122232" +
        "3222222233331111111110000000000000000000000000000000000000010200";

    public readonly byte[] Data;
    public readonly int ModulesStart, ModulesEnd;
    public readonly List<Module> Modules = new List<Module>();
    public readonly List<Row>[] Tables = new List<Row>[7];
    int pos;
    Module module;

    public ScriptCache(byte[] data)
    {
        Data = data;
        Skip(20);
        ModulesStart = pos;
        Repeat(ReadModule);
        ModulesEnd = pos;
        Func<Row>[] readers = { TypeRow, IdRow, FunctionRow, IdRow, GlobalRow, NameRow, PropertyRow };
        for (int i = 0; i < readers.Length; i++)
        {
            var rows = Tables[i] = new List<Row>();
            var reader = readers[i];
            Repeat(() =>
            {
                int start = pos;
                var row = reader();
                row.Start = start;
                row.End = pos;
                rows.Add(row);
            });
        }
        if (pos != data.Length) throw new InvalidDataException("Unknown data at the end");
    }

    public IEnumerable<int> Instructions(Function function)
    {
        int end = function.Code + function.Words * 4;
        for (int at = function.Code; at < end;)
        {
            int size = (OpcodeWords[Data[at]] - '0') * 4;
            if (size == 0 || at + size > end) throw new InvalidDataException("Invalid opcode in " + function.Name);
            yield return at;
            at += size;
        }
    }

    void Skip(int size)
    {
        if (size < 0 || size > Data.Length - pos) throw new InvalidDataException("Unexpected end of file");
        pos += size;
    }

    int Int() { Skip(4); return BitConverter.ToInt32(Data, pos - 4); }

    ulong Pointer() { Skip(8); return BitConverter.ToUInt64(Data, pos - 8); }

    bool Bool()
    {
        int value = Int();
        if (value != 0 && value != 1) throw new InvalidDataException("Invalid boolean");
        return value == 1;
    }

    void Bools(int count) { for (int i = 0; i < count; i++) Bool(); }

    string Text() { return Text(1); }

    string Text(int terminator)
    {
        int length = Int();
        if (length == 0) return "";
        int width = length < 0 ? 2 : 1, start = pos;
        Skip(checked((Math.Abs(length) + terminator) * width));
        return (length < 0 ? Encoding.Unicode : Encoding.UTF8).GetString(Data, start, pos - start - width);
    }

    void Repeat(Action read)
    {
        int count = Int();
        if (count < 0 || count > 1000000) throw new InvalidDataException("Invalid array size");
        for (int i = 0; i < count; i++) read();
    }

    void Texts() { Repeat(() => Text()); }
    void Ints() { Repeat(() => Int()); }
    void Pointers() { Repeat(() => Pointer()); }
    void DataType() { Bools(6); Pointer(); Int(); }
    void DataTypes() { Repeat(DataType); }
    void FunctionId() { module.FunctionIds.Add(pos); Pointer(); }

    void ReadModule()
    {
        module = new Module { Start = pos };
        Modules.Add(module);
        Text(0);
        module.Name = Text();
        Repeat(() => ReadFunction(""));
        Repeat(ReadClass);
        Repeat(() => { Text(); Text(); Texts(); Ints(); });
        Repeat(ReadGlobal);
        Repeat(() => { Text(); Text(); Text(); DataTypes(); Ints(); Texts(); DataType(); });
        Pointer();
        Texts();
        Text();
        Texts();
        Texts();
        Text();
        Texts();
        module.End = pos;
    }

    void ReadFunction(string owner)
    {
        var function = new Function { Name = owner + Text() };
        Text();
        DataType();
        DataTypes();
        Texts();
        Ints();
        Texts();
        Int();
        function.Words = Int();
        function.Code = pos;
        Skip(checked(function.Words * 4));
        Ints();
        Int();
        Pointers();
        Ints();
        Int();
        for (int i = 0; i < 3; i++) Ints();
        Int();
        function.Hash = Int();
        Int();
        Ints();
        if (Bool()) { Text(); Texts(); Texts(); Bools(18); }
        module.Functions.Add(function);
    }

    void ReadClass()
    {
        string name = Text();
        module.Classes.Add(name);
        Action method = () => ReadFunction(name + "::");
        Text();
        Int();
        Repeat(ReadClassProperty);
        Repeat(method);
        Ints();
        Pointer();
        Pointer();
        Repeat(method);
        Repeat(FunctionId);
        Repeat(FunctionId);
        Repeat(method);
        Ints();
        if (Bool()) { Text(); Text(); Bools(7); Text(); Text(); Bool(); Texts(); Texts(); Text(); }
    }

    void ReadClassProperty()
    {
        Text();
        DataType();
        Bools(2);
        if (!Bool()) return;
        Texts();
        Texts();
        Bools(9);
        bool replicated = Bool();
        Bools(3);
        if (replicated) { Int(); Bool(); }
        Bools(3);
    }

    void ReadGlobal()
    {
        string name = Text();
        Text();
        DataType();
        if (Bool()) return;
        if (Bool()) { Pointer(); return; }
        Bool();
        ReadFunction(name + "::");
    }

    Row Named(bool twoMore)
    {
        var row = new Row { Key = Pointer(), Name = Text() };
        if (twoMore) { Text(); Text(); }
        return row;
    }

    Row TypeRow() { var row = Named(true); DataTypes(); return row; }
    Row IdRow() { var row = new Row { Key = (uint)Int() }; Pointer(); return row; }
    Row FunctionRow() { var row = Named(true); Bools(3); Pointer(); DataTypes(); DataType(); return row; }
    Row GlobalRow() { var row = Named(true); Bool(); return row; }
    Row NameRow() { return new Row { Name = Text() }; }
    Row PropertyRow() { var row = Named(false); Int(); return row; }
}

public static class KnifeMerge
{
    const byte PushInt = 0x02, CallEngine = 0x3D;
    const uint HandleFlags = 0x60000000, TypeNumber = 0x03FFFFFF;

    // Index of the 32-bit instruction word with the ID, by opcode.
    static readonly Dictionary<byte, int> TypeIdWords = new Dictionary<byte, int>
        { { 0x2E, 1 }, { 0x4C, 1 }, { 0x4F, 1 }, { 0xB2, 1 }, { 0xB8, 2 }, { 0xB9, 2 } };
    static readonly Dictionary<byte, int> FunctionIdWords = new Dictionary<byte, int>
        { { 0x09, 1 }, { 0x40, 3 }, { 0x8B, 1 } };

    static bool IsKnife(ScriptCache.Module module) { return module.Name.StartsWith("VholumeKnife."); }

    public static bool HasKnife(string path)
    {
        return new ScriptCache(File.ReadAllBytes(path)).Modules.Any(IsKnife);
    }

    // True if the current file is this backup with only the knife added.
    public static bool IsBackupOf(string backupPath, string currentPath)
    {
        var backup = new ScriptCache(File.ReadAllBytes(backupPath));
        var current = new ScriptCache(File.ReadAllBytes(currentPath));
        int start = backup.ModulesStart + 4;
        return !backup.Modules.Any(IsKnife)
            && current.Modules.Count(m => !IsKnife(m)) == backup.Modules.Count
            && current.Data.Skip(start).Take(backup.ModulesEnd - start)
                .SequenceEqual(backup.Data.Skip(start).Take(backup.ModulesEnd - start));
    }

    public static bool IsMergeOf(string gamePath, string modPath, string currentPath)
    {
        return Merge(gamePath, modPath).SequenceEqual(File.ReadAllBytes(currentPath));
    }

    public static byte[] Merge(string gamePath, string modPath)
    {
        var game = new ScriptCache(File.ReadAllBytes(gamePath));
        var mod = new ScriptCache(File.ReadAllBytes(modPath));
        CheckConflicts(game, mod);

        var types = NewIds(game, mod, ScriptCache.TypeIds, TypeNumber);
        var functions = NewIds(game, mod, ScriptCache.FunctionIds, 0x7FFFFFFF);
        var output = (byte[])mod.Data.Clone();
        PatchCode(mod, output, types, functions, game.Tables[ScriptCache.Names].Count);
        PatchClasses(mod, output, functions);
        PatchTables(mod, output, types, functions);

        using (var file = new MemoryStream())
        {
            file.Write(game.Data, 0, game.ModulesStart);
            Join(file, game.Data, game.ModulesStart + 4, game.ModulesEnd, game.Modules.Count,
                output, mod.ModulesStart + 4, mod.ModulesEnd, mod.Modules.Count);
            for (int i = 0; i < game.Tables.Length; i++)
            {
                List<ScriptCache.Row> a = game.Tables[i], b = mod.Tables[i];
                Join(file, game.Data, a[0].Start, a[a.Count - 1].End, a.Count,
                    output, b.Count > 0 ? b[0].Start : 0, b.Count > 0 ? b[b.Count - 1].End : 0, b.Count);
            }
            byte[] result = file.ToArray();
            Check(new ScriptCache(result));
            return result;
        }
    }

    static void Join(Stream file, byte[] a, int aStart, int aEnd, int aCount, byte[] b, int bStart, int bEnd, int bCount)
    {
        file.Write(BitConverter.GetBytes(aCount + bCount), 0, 4);
        file.Write(a, aStart, aEnd - aStart);
        file.Write(b, bStart, bEnd - bStart);
    }

    // The upper bits of an ID are flags and stay the same.
    static Dictionary<uint, uint> NewIds(ScriptCache game, ScriptCache mod, int table, uint number)
    {
        uint next = game.Tables[table].Max(row => (uint)row.Key & number) + 1;
        return mod.Tables[table].ToDictionary(row => (uint)row.Key, row => (uint)row.Key & ~number | next++);
    }

    static void PatchCode(ScriptCache mod, byte[] output, Dictionary<uint, uint> types,
        Dictionary<uint, uint> functions, int firstName)
    {
        var nameGetters = new HashSet<ulong>(
            mod.Tables[ScriptCache.Functions].Where(row => row.Name == "__STATIC_NAME").Select(row => row.Key));
        foreach (var function in mod.Modules.SelectMany(m => m.Functions))
        {
            int previous = -1;
            foreach (int at in mod.Instructions(function))
            {
                byte opcode = mod.Data[at];
                int word, size = ScriptCache.OpcodeWords[opcode] - '0';
                if (TypeIdWords.TryGetValue(opcode, out word))
                {
                    uint value = Read(mod.Data, at + word * 4), id = value & ~HandleFlags;
                    if (id > 0xFF) // Built-in types such as int are lower
                        Write(output, at + word * 4, types[id] | value & HandleFlags);
                }
                else if (FunctionIdWords.TryGetValue(opcode, out word))
                {
                    uint id = Read(mod.Data, at + word * 4);
                    if (id != 0) Write(output, at + word * 4, functions[id]);
                }
                else if (opcode == CallEngine && nameGetters.Contains(BitConverter.ToUInt64(mod.Data, at + 4)))
                {
                    if (previous < 0 || mod.Data[previous] != PushInt)
                        throw new InvalidDataException("Name index is not a constant in " + function.Name);
                    Write(output, previous + 4, Read(mod.Data, previous + 4) + (uint)firstName);
                }
                else
                {
                    for (int i = 1; i < size; i++)
                    {
                        uint value = Read(mod.Data, at + i * 4);
                        if (value > 0xFFFF && types.ContainsKey(value & ~HandleFlags))
                            throw new InvalidDataException("Type ID in an unknown instruction in " + function.Name);
                    }
                }
                previous = at;
            }
        }
    }

    static void PatchClasses(ScriptCache mod, byte[] output, Dictionary<uint, uint> functions)
    {
        foreach (int at in mod.Modules.SelectMany(m => m.FunctionIds))
        {
            uint id = Read(mod.Data, at);
            if (id != 0) Write(output, at, functions[id]);
        }
    }

    static void PatchTables(ScriptCache mod, byte[] output, Dictionary<uint, uint> types,
        Dictionary<uint, uint> functions)
    {
        foreach (var row in mod.Tables[ScriptCache.TypeIds]) Write(output, row.Start, types[(uint)row.Key]);
        foreach (var row in mod.Tables[ScriptCache.FunctionIds]) Write(output, row.Start, functions[(uint)row.Key]);
        foreach (var row in mod.Tables[ScriptCache.Properties])
        {
            // Key: member offset, type ID, 1. The type ID is repeated at the end of the row.
            uint id = types[(uint)row.Key >> 1];
            Write(output, row.Start, id << 1 | 1);
            Write(output, row.End - 4, id);
        }
    }

    static void CheckConflicts(ScriptCache game, ScriptCache mod)
    {
        Func<ScriptCache, IEnumerable<object>>[] sets =
        {
            c => c.Modules.Select(m => (object)m.Name),
            c => c.Modules.SelectMany(m => m.Classes),
            c => c.Modules.SelectMany(m => m.Functions).Select(f => (object)f.Hash),
            // Keys of these tables are pointers from the compiler run.
            c => c.Tables[ScriptCache.Types].Select(r => (object)r.Key),
            c => c.Tables[ScriptCache.Functions].Select(r => (object)r.Key),
            c => c.Tables[ScriptCache.Globals].Select(r => (object)r.Key),
        };
        foreach (var set in sets)
        {
            object common = set(game).Intersect(set(mod)).FirstOrDefault();
            if (common != null) throw new InvalidDataException("Already in the game: " + common);
        }
    }

    static void Check(ScriptCache cache)
    {
        var ids = new HashSet<uint>(cache.Tables[ScriptCache.FunctionIds].Select(row => (uint)row.Key)) { 0 };
        var engine = new HashSet<ulong>(cache.Tables[ScriptCache.Functions].Select(row => row.Key));
        foreach (var module in cache.Modules)
        {
            bool valid = module.FunctionIds.All(at => ids.Contains(Read(cache.Data, at)));
            foreach (int at in module.Functions.SelectMany(f => cache.Instructions(f)))
            {
                int word;
                byte opcode = cache.Data[at];
                if (FunctionIdWords.TryGetValue(opcode, out word)) valid &= ids.Contains(Read(cache.Data, at + word * 4));
                if (opcode == CallEngine) valid &= engine.Contains(BitConverter.ToUInt64(cache.Data, at + 4));
            }
            if (!valid) throw new InvalidDataException("Unknown function in " + module.Name);
        }
    }

    static uint Read(byte[] data, int at) { return BitConverter.ToUInt32(data, at); }

    static void Write(byte[] data, int at, uint value) { BitConverter.GetBytes(value).CopyTo(data, at); }
}
