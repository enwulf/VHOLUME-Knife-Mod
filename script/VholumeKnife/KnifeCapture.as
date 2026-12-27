class UKnifeOverlay : UUserWidget
{
    void Show(UMaterialInterface Material, UTexture Frame)
    {
        UImage Image = Cast<UImage>(ConstructWidget(UImage));
        SetRootWidget(Image);
        Image.SetBrushFromMaterial(Material);
        Image.GetDynamicMaterial().SetTextureParameterValue(n"Frame", Frame);
        SetVisibility(ESlateVisibility::HitTestInvisible);
        AddToViewport(-10);
    }
}

// Draws the knife apart from the world, so it keeps the 4:3 view of the original and never clips into walls.
class AKnifeCapture : ASceneCapture2D
{
    private UPrimitiveComponent Subject;
    private UTextureRenderTarget2D Target;
    private UKnifeOverlay Overlay;
    private FVector2D Size;
    private float NextResize = 0;

    void Open(APlayerController Player, UPrimitiveComponent InSubject, UMaterialInterface Material)
    {
        Subject = InSubject;
        Size = GetScreenSize();
        Target = Rendering::CreateRenderTarget2D(int(Size.X), int(Size.Y),
            ETextureRenderTargetFormat::RTF_RGBA16f, FLinearColor(0, 0, 0, 65504));

        AttachToComponent(Player.PlayerCameraManager.RootComponent, NAME_None, EAttachmentRule::SnapToTarget,
            EAttachmentRule::SnapToTarget, EAttachmentRule::KeepRelative, false);
        CaptureComponent2D.PrimitiveRenderMode = ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList;
        // Linear depth in alpha
        CaptureComponent2D.CaptureSource = ESceneCaptureSource::SCS_SceneColorSceneDepth;
        CaptureComponent2D.bCaptureOnMovement = false;
        CaptureComponent2D.bCaptureEveryFrame = true;
        CaptureComponent2D.ShowOnlyComponent(Subject);
        CaptureComponent2D.FOVAngle = float32(GetFOV());
        CaptureComponent2D.TextureTarget = Target;

        Overlay = Cast<UKnifeOverlay>(WidgetBlueprint::CreateWidget(UKnifeOverlay, Player));
        Overlay.Show(Material, Target);
        Subject.SetVisibleInSceneCaptureOnly(true);
    }

    void Close()
    {
        Overlay.RemoveFromParent();
        if (IsValid(Subject))
            Subject.SetVisibleInSceneCaptureOnly(false);
        DestroyActor();
    }

    float GetFOV() const
    {
        return GoldSrc::GetViewmodelFOV(Size.X, Size.Y);
    }

    UFUNCTION(BlueprintOverride)
    void Tick(float DeltaSeconds)
    {
        float Now = Gameplay::GetTimeSeconds();
        if (Now < NextResize || Target == nullptr)
            return;
        NextResize = Now + 0.5;
        FVector2D NewSize = GetScreenSize();
        if (NewSize == Size)
            return;
        Size = NewSize;
        Rendering::ResizeRenderTarget2D(Target, int(Size.X), int(Size.Y));
        CaptureComponent2D.FOVAngle = float32(GetFOV());
    }

    private FVector2D GetScreenSize() const
    {
        FVector2D Screen = WidgetLayout::GetViewportSize();
        if (Screen.X >= 1 && Screen.Y >= 1)
            return Screen;
        return Size.X > 0 ? Size : FVector2D(1280, 720);
    }
}
