enum EKnifeHit
{
    None,
    Wall,
    Body,
}

class AKnifeViewmodel : ASkeletalMeshActor
{
    // Tick after the camera has moved.
    default PrimaryActorTick.TickGroup = ETickingGroup::TG_PostUpdateWork;
    // UE needs previous bone transforms before creating the render proxy.
    default SkeletalMeshComponent.bPerBoneMotionBlur = true;

    private UKnifeSettings Settings;
    private APlayerController Player;
    private ACharacter Character;
    private AKnifeCapture Capture;
    private UInputMappingContext BlockRMB;
    private TMap<FName, UObject> Assets;
    private TArray<FName> HiddenBones;
    private TArray<UMaterialInterface> OriginalMaterials;

    private bool bSecondSwing = false;
    private float PrimaryAt;
    private float SecondaryAt;
    private float IdleAt;
    private float BobPhase = 0;
    private float ShownFOV = 0;

    void Equip(APlayerController InPlayer, ACharacter InCharacter, UKnifeSettings InSettings)
    {
        Player = InPlayer;
        Character = InCharacter;
        Settings = InSettings;

        SetActorEnableCollision(false);
        SkeletalMeshComponent.SetCollisionEnabled(ECollisionEnabled::NoCollision);
        SkeletalMeshComponent.SetCastShadow(false);
        SkeletalMeshComponent.SetSkeletalMeshAsset(Cast<USkeletalMesh>(FindAsset(n"SK_Knife")));
        AttachToComponent(Player.PlayerCameraManager.RootComponent, NAME_None, EAttachmentRule::SnapToTarget,
            EAttachmentRule::SnapToTarget, EAttachmentRule::KeepRelative, false);
        for (int i = 0; i < SkeletalMeshComponent.GetNumMaterials(); i++)
            OriginalMaterials.Add(SkeletalMeshComponent.GetMaterial(i));

        ApplyLighting();
        HideArm(n"upperarm_l");
        HideArm(n"upperarm_r");
        CaptureRMB();
        Play(n"A_Knife_Draw");
        PlaySound(n"S_Knife_Deploy", 0.30);

        float Now = Gameplay::GetTimeSeconds();
        PrimaryAt = SecondaryAt = Now + 0.75;
        IdleAt = Now + 1.5;
    }

    void Unequip()
    {
        if (Capture != nullptr)
            Capture.Close();
        if (BlockRMB != nullptr && IsValid(Player))
            UEnhancedInputLocalPlayerSubsystem::Get(Player).RemoveMappingContext(BlockRMB, FModifyContextOptions());
        if (IsValid(Character))
        {
            for (FName Bone : HiddenBones)
                Character.Mesh.UnHideBoneByName(Bone);
        }
        DestroyActor();
    }

    void ApplyLighting()
    {
        bool bGoldSrc = Settings.IsOn(EKnifeOption::Lighting);
        if (bGoldSrc && Capture == nullptr)
        {
            for (int i = 0; i < OriginalMaterials.Num(); i++)
            {
                // MI_Blade -> MI_GoldSrc_Blade
                FString Label = "MI_GoldSrc_" + OriginalMaterials[i].GetName().ToString().RightChop(3);
                SkeletalMeshComponent.SetMaterial(i, Cast<UMaterialInterface>(FindAsset(FName(Label))));
            }
            Capture = Cast<AKnifeCapture>(SpawnActor(AKnifeCapture));
            Capture.Open(Player, SkeletalMeshComponent, Cast<UMaterialInterface>(FindAsset(n"M_KnifeOverlay")));
        }
        else if (!bGoldSrc && Capture != nullptr)
        {
            for (int i = 0; i < OriginalMaterials.Num(); i++)
                SkeletalMeshComponent.SetMaterial(i, OriginalMaterials[i]);
            Capture.Close();
            Capture = nullptr;
        }
        ShownFOV = 0;
        if (!bGoldSrc)
            return;

        TArray<float32> Levels;
        Levels.Add(0.08);
        Levels.Add(0.18);
        Levels.Add(0.36);
        Levels.Add(0.63);
        Levels.Add(1.0);
        Levels.Add(1.6);
        float32 Brightness = Levels[Settings.Get(EKnifeOption::Brightness) - 1];
        SkeletalMeshComponent.SetScalarParameterValueOnMaterials(n"Brightness", Brightness);
    }

    void UpdateAttacks(bool bPrimary, bool bSecondary)
    {
        float Now = Gameplay::GetTimeSeconds();
        if (bSecondary && Now >= SecondaryAt)
            Stab();
        else if (bPrimary && Now >= PrimaryAt)
            Slash();
        else if (!bPrimary && !bSecondary && Now >= IdleAt)
        {
            Play(n"A_Knife_Idle");
            IdleAt = Now + 20;
        }
    }

    UFUNCTION(BlueprintOverride)
    void Tick(float DeltaSeconds)
    {
        if (!IsValid(Character) || !IsValid(Player) || Player.PlayerCameraManager == nullptr)
            return;
        UpdateScale();
        float Bob = 0;
        if (Settings.IsOn(EKnifeOption::Bob))
            Bob = GoldSrc::GetBob(BobPhase, DeltaSeconds, Character.CharacterMovement.Velocity.Size2D());
        else
            BobPhase = 0;
        FRotator Look = Player.PlayerCameraManager.GetCameraRotation();
        SkeletalMeshComponent.SetRelativeLocationAndRotation(
            GoldSrc::GetLocation(Bob, Look), GoldSrc::GetRotation(Bob, Look));
    }

    private void Slash()
    {
        EKnifeHit Hit = Trace(48);
        Play(bSecondSwing ? n"A_Knife_SlashB" : n"A_Knife_SlashA");
        bSecondSwing = !bSecondSwing;
        PlayHitSound(Hit, FName(f"S_Knife_Hit{Math::RandRange(1, 4)}"));
        SetCooldowns(Hit == EKnifeHit::None ? 0.35 : 0.40, 0.50);
    }

    private void Stab()
    {
        EKnifeHit Hit = Trace(32);
        bool bHit = Hit != EKnifeHit::None;
        Play(bHit ? n"A_Knife_StabHit" : n"A_Knife_Stab");
        PlayHitSound(Hit, n"S_Knife_Stab");
        SetCooldowns(bHit ? 1.1 : 1.0, bHit ? 1.1 : 1.0);
    }

    private void SetCooldowns(float Primary, float Secondary)
    {
        float Now = Gameplay::GetTimeSeconds();
        PrimaryAt = Now + Primary;
        SecondaryAt = Now + Secondary;
        IdleAt = Now + 2;
    }

    private EKnifeHit Trace(float Range) const
    {
        FVector Start = Player.PlayerCameraManager.GetCameraLocation();
        FVector End = Start + Player.PlayerCameraManager.GetCameraRotation().ForwardVector * Range * GoldSrc::CmPerUnit;
        TArray<AActor> Ignored;
        Ignored.Add(Character);
        FHitResult Hit;
        bool bHit = System::LineTraceSingle(Start, End, ETraceTypeQuery::Visibility, false, Ignored,
            EDrawDebugTrace::None, Hit, true);
        if (!bHit)
        {
            bHit = System::SphereTraceSingle(Start, End, 12, ETraceTypeQuery::Visibility, false, Ignored,
                EDrawDebugTrace::None, Hit, true);
        }
        if (!bHit)
            return EKnifeHit::None;
        return Cast<APawn>(Hit.GetActor()) != nullptr ? EKnifeHit::Body : EKnifeHit::Wall;
    }

    private void PlayHitSound(EKnifeHit Hit, FName BodySound)
    {
        if (Hit == EKnifeHit::Body)
            PlaySound(BodySound, GetBodyVolume(BodySound));
        else if (Hit == EKnifeHit::Wall)
            PlaySound(n"S_Knife_HitWall", 0.29, Math::RandRange(0.98, 1.01));
        else if (Math::RandRange(0, 1) == 0)
            PlaySound(n"S_Knife_Slash1", 0.50, 0.94);
        else
            PlaySound(n"S_Knife_Slash2", 0.60, 0.94);
    }

    private float GetBodyVolume(FName Sound) const
    {
        if (Sound == n"S_Knife_Stab")
            return 0.24;
        if (Sound == n"S_Knife_Hit1")
            return 0.19;
        return Sound == n"S_Knife_Hit3" ? 0.26 : 0.28;
    }

    private void Play(FName Animation)
    {
        SkeletalMeshComponent.PlayAnimation(Cast<UAnimSequence>(FindAsset(Animation)), false);
    }

    private void PlaySound(FName Sound, float Volume, float Pitch = 1)
    {
        if (Settings.IsOn(EKnifeOption::Sounds))
        {
            Gameplay::PlaySound2D(Cast<USoundBase>(FindAsset(Sound)), float32(Volume), float32(Pitch), 0,
                nullptr, nullptr, false);
        }
    }

    private UObject FindAsset(FName Label)
    {
        UObject Asset;
        if (Assets.Find(Label, Asset))
            return Asset;
        Asset = LoadObject(nullptr, f"/Game/VholumeKnife/{Label}.{Label}");
        if (Asset == nullptr)
            Error(f"[VholumeKnife] Missing asset {Label}, is VholumeKnife_P.pak installed?");
        Assets.Add(Label, Asset);
        return Asset;
    }

    // Stretches the model in depth to look the same at any FOV.
    private void UpdateScale()
    {
        float FOV = Capture != nullptr ? Capture.GetFOV() : float(Player.PlayerCameraManager.GetFOVAngle());
        if (FOV <= 30 || FOV >= 160 || Math::Abs(FOV - ShownFOV) <= 0.05)
            return;
        ShownFOV = FOV;
        float Depth = Capture != nullptr ? 1.0 : 4.0 / 3.0 / Math::Tan(Math::DegreesToRadians(FOV / 2.0));
        SkeletalMeshComponent.SetRelativeScale3D(FVector(Depth, 1, 1));
    }

    private void HideArm(FName Bone)
    {
        if (Character.Mesh.IsBoneHiddenByName(Bone))
            return;
        Character.Mesh.HideBoneByName(Bone, EPhysBodyOp::PBO_None);
        HiddenBones.Add(Bone);
    }

    // The mapping context keeps the game from reacting to RMB while the knife is out.
    private void CaptureRMB()
    {
        BlockRMB = Cast<UInputMappingContext>(FindAsset(n"IMC_Knife"));
        UEnhancedInputLocalPlayerSubsystem::Get(Player).AddMappingContext(BlockRMB, 100, FModifyContextOptions());
    }
}
