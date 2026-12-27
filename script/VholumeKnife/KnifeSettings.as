enum EKnifeOption
{
    Enabled,
    Lighting,
    Brightness,
    Bob,
    Sounds,
    Language,
}

enum EKnifeAction
{
    Menu,
    Up,
    Down,
    Left,
    Right,
    Confirm,
    Primary,
    Secondary,
}

// Options and keys, stored in Saved/VholumeKnife.ini.
class UKnifeSettings : UObject
{
    private TArray<FString> OptionNames;
    private TArray<int> Options;
    private TArray<FString> ActionNames;
    private TArray<FName> DefaultKeys;
    private TArray<FName> Keys;

    void Load()
    {
        AddOption("enabled", 1);
        AddOption("lighting", 1);
        AddOption("brightness", 1);
        AddOption("bob", 1);
        AddOption("sounds", 1);
        AddOption("language", 1);

        AddAction("menu", n"F7");
        AddAction("up", n"Up");
        AddAction("down", n"Down");
        AddAction("left", n"Left");
        AddAction("right", n"Right");
        AddAction("confirm", n"Enter");
        AddAction("primary", n"LeftMouseButton");
        AddAction("secondary", n"RightMouseButton");

        FString Text;
        if (!FFileHelper::LoadFileToString(Text, GetPath()))
        {
            Save();
            return;
        }
        TArray<FString> Lines;
        Text.ParseIntoArray(Lines, "\n");
        for (const FString& Line : Lines)
        {
            FString Label, Value;
            if (Line.Split("=", Label, Value))
                Read(Label.TrimStartAndEnd().ToLower(), Value.TrimStartAndEnd());
        }
        if (HasDuplicateKeys())
        {
            Warning("[VholumeKnife] One key is used twice, using the default keys");
            Keys = DefaultKeys;
        }
    }

    int Get(EKnifeOption Option) const
    {
        return Options[int(Option)];
    }

    bool IsOn(EKnifeOption Option) const
    {
        return Get(Option) != 0;
    }

    void Set(EKnifeOption Option, int Value)
    {
        Options[int(Option)] = Value;
        Save();
    }

    FKey GetKey(EKnifeAction Action) const
    {
        return FKey(Keys[int(Action)]);
    }

    FString GetLanguage() const
    {
        return IsOn(EKnifeOption::Language) ? "EN" : "RU";
    }

    private void AddOption(FString Label, int Value)
    {
        OptionNames.Add(Label);
        Options.Add(Value);
    }

    private void AddAction(FString Label, FName Key)
    {
        ActionNames.Add(Label);
        DefaultKeys.Add(Key);
        Keys.Add(Key);
    }

    private void Read(FString Label, FString Value)
    {
        int Action = ActionNames.FindIndex(Label);
        if (Action >= 0)
        {
            FKey Key = FKey(FName(Value));
            if (Key.IsValid())
                Keys[Action] = Key.GetKeyName();
            else
                Warning(f"[VholumeKnife] Unknown key: {Label}={Value}");
            return;
        }
        int Option = OptionNames.FindIndex(Label);
        if (Option < 0)
            return;
        if (Option == int(EKnifeOption::Language))
            Options[Option] = Value.ToLower() == "ru" ? 0 : 1;
        else if (Value.IsNumeric())
        {
            bool bBrightness = Option == int(EKnifeOption::Brightness);
            Options[Option] = Math::Clamp(String::Conv_StringToInt(Value), bBrightness ? 1 : 0, bBrightness ? 6 : 1);
        }
    }

    private void Save() const
    {
        FString Text;
        for (int i = 0; i < Options.Num(); i++)
        {
            FString Value = i == int(EKnifeOption::Language) ? GetLanguage() : f"{Options[i]}";
            Text += f"{OptionNames[i]}={Value}\n";
        }
        Text += "\n";
        for (int i = 0; i < Keys.Num(); i++)
            Text += f"{ActionNames[i]}={Keys[i]}\n";
        if (!FFileHelper::SaveStringToFile(Text, GetPath()))
            Warning(f"[VholumeKnife] Could not write {GetPath()}");
    }

    private bool HasDuplicateKeys() const
    {
        for (int i = 0; i < Keys.Num(); i++)
        {
            if (Keys.FindIndex(Keys[i]) != i)
                return true;
        }
        return false;
    }

    private FString GetPath() const
    {
        return FPaths::ProjectSavedDir() + "VholumeKnife.ini";
    }
}
