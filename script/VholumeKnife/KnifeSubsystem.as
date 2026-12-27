// Gives the local player the knife and handles its keys.
class UKnifeSubsystem : UScriptWorldSubsystem
{
    default bTickWhenPaused = true;

    private UKnifeSettings Settings;
    private APlayerController Player;
    private AKnifeViewmodel Knife;
    private UKnifeMenu Menu;
    private EKnifeOption SelectedOption = EKnifeOption::Enabled;
    // Ignore attack buttons held since the menu or a pause until they are released.
    private bool bWaitRelease = false;

    UFUNCTION(BlueprintOverride)
    void Initialize()
    {
        Settings = Cast<UKnifeSettings>(NewObject(this, UKnifeSettings));
        Settings.Load();
    }

    UFUNCTION(BlueprintOverride)
    void Deinitialize()
    {
        CloseMenu();
    }

    UFUNCTION(BlueprintOverride)
    void Tick(float DeltaTime)
    {
        ACharacter Character = FindCharacter();
        if (Knife != nullptr && (Character == nullptr || !IsValid(Knife) || Knife.GetOwner() != Character))
            Unequip();
        if (Character == nullptr || Gameplay::IsGamePaused() || Player.bShowMouseCursor)
        {
            CloseMenu();
            bWaitRelease = true;
            return;
        }

        UpdateMenu();
        if (!Settings.IsOn(EKnifeOption::Enabled))
        {
            Unequip();
            return;
        }
        if (Knife == nullptr)
        {
            Knife = Cast<AKnifeViewmodel>(SpawnActor(AKnifeViewmodel));
            Knife.SetOwner(Character);
            Knife.Equip(Player, Character, Settings);
        }
        UpdateAttacks();
    }

    private ACharacter FindCharacter()
    {
        Player = Gameplay::GetPlayerController(0);
        if (Player == nullptr || !Player.IsLocalPlayerController() || Player.PlayerCameraManager == nullptr)
            return nullptr;
        ACharacter Character = Cast<ACharacter>(Player.GetControlledPawn());
        if (Character == nullptr || Character.GetClass().GetName() != n"BP_NewParkourCharacter_C")
            return nullptr;
        return Character;
    }

    private void Unequip()
    {
        if (IsValid(Knife))
            Knife.Unequip();
        Knife = nullptr;
    }

    private void UpdateAttacks()
    {
        bool bPrimary = IsHeld(EKnifeAction::Primary);
        bool bSecondary = IsHeld(EKnifeAction::Secondary);
        if (Menu != nullptr)
            bWaitRelease = true;
        else if (bWaitRelease)
            bWaitRelease = bPrimary || bSecondary;
        else
            Knife.UpdateAttacks(bPrimary, bSecondary);
    }

    private void UpdateMenu()
    {
        if (IsPressed(EKnifeAction::Menu))
        {
            if (Menu != nullptr)
                CloseMenu();
            else
                OpenMenu();
            return;
        }
        if (Menu == nullptr)
            return;
        if (IsPressed(EKnifeAction::Up))
            Menu.MoveSelection(-1);
        else if (IsPressed(EKnifeAction::Down))
            Menu.MoveSelection(1);
        else if (IsPressed(EKnifeAction::Left))
            ChangeOption(-1);
        else if (IsPressed(EKnifeAction::Right))
            ChangeOption(1);
        else if (IsPressed(EKnifeAction::Confirm))
            ChangeOption(0);
    }

    private void ChangeOption(int Step)
    {
        Menu.ChangeValue(Step);
        EKnifeOption Option = Menu.GetSelected();
        if (Knife != nullptr && (Option == EKnifeOption::Lighting || Option == EKnifeOption::Brightness))
            Knife.ApplyLighting();
    }

    private void OpenMenu()
    {
        Menu = Cast<UKnifeMenu>(WidgetBlueprint::CreateWidget(UKnifeMenu, Player));
        Menu.Open(Settings, SelectedOption);
    }

    private void CloseMenu()
    {
        if (Menu == nullptr)
            return;
        SelectedOption = Menu.GetSelected();
        Menu.Close();
        Menu = nullptr;
    }

    // A quick click can be released before this frame.
    private bool IsHeld(EKnifeAction Action) const
    {
        return Player.IsInputKeyDown(Settings.GetKey(Action)) || IsPressed(Action);
    }

    private bool IsPressed(EKnifeAction Action) const
    {
        return Player.WasInputKeyJustPressed(Settings.GetKey(Action));
    }
}
