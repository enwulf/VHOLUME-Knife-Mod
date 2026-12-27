// Settings panel. Drawn from scratch after every change, coordinates are pixels at 1080p.
class UKnifeMenu : UUserWidget
{
    private UKnifeSettings Settings;
    private UCanvasPanel Canvas;
    private EKnifeOption Selected;
    private FInputActionKeyMapping ConfirmMapping;

    private float LeftEdge = 32;
    private float TextStretch = 1.32;
    private FLinearColor White = FLinearColor::White;
    private FLinearColor Muted = FLinearColor(0.36, 0.36, 0.36, 1);

    void Open(UKnifeSettings InSettings, EKnifeOption InSelected)
    {
        Settings = InSettings;
        Selected = InSelected;
        Canvas = Cast<UCanvasPanel>(ConstructWidget(UCanvasPanel));
        SetRootWidget(Canvas);
        SetVisibility(ESlateVisibility::HitTestInvisible);
        // Text can be measured only after the widget is on screen.
        AddToViewport(100);
        Draw();
        ReserveConfirm();
    }

    void Close()
    {
        UInputSettings::GetInputSettings().RemoveActionMapping(ConfirmMapping);
        RemoveFromParent();
    }

    EKnifeOption GetSelected() const
    {
        return Selected;
    }

    void MoveSelection(int Step)
    {
        int Count = int(EKnifeOption::Language) + 1;
        int Row = (int(Selected) + Step + Count) % Count;
        if (Row == int(EKnifeOption::Brightness) && !Settings.IsOn(EKnifeOption::Lighting))
            Row += Step;
        Selected = EKnifeOption(Row);
        Draw();
    }

    // Step is -1 for left, 1 for right and 0 for confirm.
    void ChangeValue(int Step)
    {
        int Value = Settings.Get(Selected);
        if (Selected == EKnifeOption::Brightness)
            Value = Math::Clamp(Value + Step, 1, 6);
        else if (Step != 0 && (Selected == EKnifeOption::Lighting || Selected == EKnifeOption::Language))
            Value = Step > 0 ? 1 : 0;
        else
            Value = 1 - Value;
        if (Value != Settings.Get(Selected))
            Settings.Set(Selected, Value);
        Draw();
    }

    private void Draw()
    {
        Canvas.ClearChildren();
        DrawCheckbox(EKnifeOption::Enabled, 43, Translate("МОД", "MOD"), 16);
        DrawChoice(EKnifeOption::Lighting, 93, Translate("ОСВЕЩЕНИЕ", "LIGHTING"), "NATIVE", "GOLDSRC", 420);
        DrawBrightness(123);
        DrawCheckbox(EKnifeOption::Bob, 153, Translate("ПОКАЧИВАНИЕ (cl_bob)", "WEAPON BOB (cl_bob)"));
        DrawCheckbox(EKnifeOption::Sounds, 183, Translate("ЗВУКИ НОЖА", "KNIFE SOUNDS"));
        DrawChoice(EKnifeOption::Language, 233, Translate("ЯЗЫК", "LANGUAGE"), "RU", "EN", 464);
        DrawHelp(284);
    }

    private void DrawCheckbox(EKnifeOption Option, float Y, FString Title, float Size = 14)
    {
        DrawSelection(Option, Y);
        AddText(6, Y, Title, White, Size);
        AddBox(456, Y - 8, 16, 16, FLinearColor(0, 0, 0, 0.82));
        AddBox(456, Y - 8, 16, 2, White);
        AddBox(456, Y + 6, 16, 2, White);
        AddBox(456, Y - 6, 2, 12, White);
        AddBox(470, Y - 6, 2, 12, White);
        if (Settings.IsOn(Option))
            AddBox(460, Y - 4, 8, 8, White);
    }

    private void DrawChoice(EKnifeOption Option, float Y, FString Title, FString First, FString Second, float Divider)
    {
        DrawSelection(Option, Y);
        AddText(6, Y, Title, White);
        bool bSecond = Settings.IsOn(Option);
        float FirstWidth = AddText(Divider - 14, Y, First, bSecond ? Muted : White, 14, 1);
        float SecondWidth = AddText(Divider + 14, Y, Second, bSecond ? White : Muted);
        AddBox(Divider, Y - 7, 1, 15, FLinearColor(1, 1, 1, 0.75));
        if (bSecond)
            AddBox(Divider + 14, Y + 10, SecondWidth, 2, White);
        else
            AddBox(Divider - 14 - FirstWidth, Y + 10, FirstWidth, 2, White);
        if (Option == Selected)
        {
            AddArrow(Divider - 29 - FirstWidth, Y, -1);
            AddArrow(Divider + 29 + SecondWidth, Y, 1);
        }
    }

    private void DrawBrightness(float Y)
    {
        DrawSelection(EKnifeOption::Brightness, Y);
        bool bUsed = Settings.IsOn(EKnifeOption::Lighting);
        int Value = Settings.Get(EKnifeOption::Brightness);
        FLinearColor Color = bUsed ? White : Muted;
        AddBox(13, Y - 15, 2, 16, Color);
        AddBox(15, Y - 1, 12, 2, Color);
        AddText(34, Y, Translate("ЯРКОСТЬ", "BRIGHTNESS"), Color);
        AddText(364, Y, bUsed ? f"{Value} / 6" : "—", Color, 14, 1);
        AddBox(385, Y - 2, 157, 5, Color);
        if (bUsed)
            AddBox(385 + 30 * (Value - 1), Y - 7, 6, 14, Color);
    }

    private void DrawHelp(float Y)
    {
        float X = 6;
        X = AddHelp(X, Y, EKnifeAction::Up, EKnifeAction::Down, Translate("ВЫБОР", "SELECT"));
        X = AddHelp(X, Y, EKnifeAction::Left, EKnifeAction::Right, Translate("ИЗМЕНИТЬ", "CHANGE"));
        X = AddHelp(X, Y, EKnifeAction::Confirm, EKnifeAction::Confirm, Translate("ПЕРЕКЛЮЧИТЬ", "TOGGLE"));
        AddHelp(X, Y, EKnifeAction::Menu, EKnifeAction::Menu, Translate("ЗАКРЫТЬ", "CLOSE"));
    }

    // Returns where the next hint starts.
    private float AddHelp(float X, float Y, EKnifeAction First, EKnifeAction Second, FString Title)
    {
        FString Label = GetKeyLabel(First);
        if (Second != First)
            Label += " " + GetKeyLabel(Second);
        float TitleX = X + AddText(X, Y, Label, White, 11) + 11;
        return TitleX + AddText(TitleX, Y, Title, White, 11) + 30;
    }

    private FString GetKeyLabel(EKnifeAction Action) const
    {
        FKey Key = Settings.GetKey(Action);
        if (Key == EKeys::Up)
            return "↑";
        if (Key == EKeys::Down)
            return "↓";
        if (Key == EKeys::Left)
            return "←";
        if (Key == EKeys::Right)
            return "→";
        return Key.GetDisplayName(false).ToString().ToUpper();
    }

    private FString Translate(FString Russian, FString English) const
    {
        return Settings.IsOn(EKnifeOption::Language) ? English : Russian;
    }

    private void DrawSelection(EKnifeOption Option, float Y)
    {
        if (Option != Selected)
            return;
        FSlateBrush Brush;
        Brush.DrawAs = ESlateBrushDrawType::RoundedBox;
        Brush.OutlineSettings.RoundingType = ESlateBrushRoundingType::FixedRadius;
        Brush.OutlineSettings.CornerRadii = FVector4(0, 12, 12, 0);
        AddBox(0, Y - 15, 568, 30, FLinearColor(1, 1, 1, 0.18)).SetBrush(Brush);
    }

    private void AddArrow(float X, float Y, float Direction)
    {
        for (int Side = -1; Side <= 1; Side += 2)
        {
            UImage Line = AddBox(X - 3.5, Y + Side * 2.5 - 1, 7, 2, White);
            Line.SetRenderTransformAngle(float32(-45 * Side * Direction));
        }
    }

    private UImage AddBox(float X, float Y, float Width, float Height, FLinearColor Color)
    {
        UImage Box = Cast<UImage>(ConstructWidget(UImage));
        Box.SetColorAndOpacity(Color);
        UCanvasPanelSlot BoxSlot = Canvas.AddChildToCanvas(Box);
        BoxSlot.SetPosition(FVector2D(LeftEdge + X, Y));
        BoxSlot.SetSize(FVector2D(Width, Height));
        return Box;
    }

    // Align is 0 when X is the left edge of the text and 1 when it is the right one. Returns the width.
    private float AddText(float X, float Y, FString Text, FLinearColor Color, float Size = 14, float Align = 0)
    {
        FSlateFontInfo Font;
        Font.FontObject = LoadObject(nullptr, "/Engine/EngineFonts/Roboto.Roboto");
        Font.TypefaceFontName = n"Bold";
        // Font sizes are in points, 72 per 96 pixels.
        Font.Size = float32(Size * 0.75);

        UTextBlock Block = Cast<UTextBlock>(ConstructWidget(UTextBlock));
        Block.SetFont(Font);
        Block.SetText(FText::FromString(Text));
        Block.SetColorAndOpacity(FSlateColor(Color));
        Block.SetShadowOffset(FVector2D(1 / TextStretch, 1));
        Block.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.76));
        Block.SetRenderTransformPivot(FVector2D(Align, 0.5));
        Block.SetRenderScale(FVector2D(TextStretch, 1));

        UCanvasPanelSlot TextSlot = Canvas.AddChildToCanvas(Block);
        TextSlot.SetAutoSize(true);
        TextSlot.SetAlignment(FVector2D(Align, 0.5));
        TextSlot.SetPosition(FVector2D(LeftEdge + X, Y));
        Block.ForceLayoutPrepass();
        return Block.GetDesiredSize().X * TextStretch;
    }

    // Consume the confirm key so the game doesn't also react to it.
    private void ReserveConfirm()
    {
        ConfirmMapping.ActionName = n"VholumeKnifeConfirm";
        ConfirmMapping.Key = Settings.GetKey(EKnifeAction::Confirm);
        UInputSettings::GetInputSettings().AddActionMapping(ConfirmMapping);
        ListenForInputAction(ConfirmMapping.ActionName, EInputEvent::IE_Pressed, true);
        ListenForInputAction(ConfirmMapping.ActionName, EInputEvent::IE_Released, true);
        ListenForInputAction(ConfirmMapping.ActionName, EInputEvent::IE_Repeat, true);
        SetInputActionPriority(200);
    }
}
