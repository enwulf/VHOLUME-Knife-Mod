// Viewmodel motion and knife timings of Counter-Strike 1.6.
namespace GoldSrc
{
    const float CmPerUnit = 2.54;

    // V_CalcBob: cl_bob 0.01, cl_bobcycle 0.8, cl_bobup 0.5.
    float GetBob(float& Phase, float DeltaTime, float SpeedCm)
    {
        // Fixed run speeds (1300 cm/s -> 250 units/s) avoid MaxWalkSpeed changes on jump.
        float Speed = SpeedCm * 250.0 / 1300.0;
        Phase = Math::Fmod(Phase + DeltaTime / 0.8, 1.0);
        return Math::Clamp(Speed * 0.01 * (0.3 + 0.7 * Math::Sin(Phase * 2.0 * PI)), -7.0, 4.0);
    }

    // V_CalcNormalRefdef: viewsize 120, eye bias 1/32 unit, reversed Y in UE.
    FVector GetLocation(float Bob, FRotator Look)
    {
        float P = Math::DegreesToRadians(Look.Pitch);
        float Y = Math::DegreesToRadians(Look.Yaw);
        float Horizontal = (Math::Sin(Y) - Math::Cos(Y)) / 32.0;
        float Down = -33.0 / 32.0;
        return FVector(
            0.4 * Bob + Math::Cos(P) * Horizontal + Math::Sin(P) * Down,
            (Math::Sin(Y) + Math::Cos(Y)) / 32.0,
            Math::Cos(P) * Down - Math::Sin(P) * Horizontal) * CmPerUnit;
    }

    // GoldSrc world angles converted to a camera-relative rotation.
    FRotator GetRotation(float Bob, FRotator Look)
    {
        float P = Math::DegreesToRadians(Look.Pitch);
        float D = Math::DegreesToRadians(0.5 * Bob);
        float Q = Math::DegreesToRadians(0.3 * Bob) - P;
        float SP = Math::Sin(P), CP = Math::Cos(P);
        float SD = Math::Sin(D), CD = Math::Cos(D);
        float SQ = Math::Sin(Q), CQ = Math::Cos(Q);
        return FRotator(
            Math::RadiansToDegrees(Math::Asin(Math::Clamp(-SP * CD * CQ - CP * SQ, -1.0, 1.0))),
            Math::RadiansToDegrees(Math::Atan2(SD * CQ, CP * CD * CQ - SP * SQ)),
            -Bob - Math::RadiansToDegrees(Math::Atan2(SP * SD, CP * CQ - SP * CD * SQ)));
    }

    // Vertical field of a 90 degree horizontal view at 4:3.
    float GetViewmodelFOV(float Width, float Height)
    {
        return 2.0 * Math::RadiansToDegrees(Math::Atan(0.75 * Width / Height));
    }
}
