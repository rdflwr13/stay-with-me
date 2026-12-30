package zombie.characterTextures;

public enum BloodBodyPartType {
    Hand_L,
    Hand_R,
    ForeArm_L,
    ForeArm_R,
    UpperArm_L,
    UpperArm_R,
    Torso_Upper,
    Torso_Lower,
    Head,
    Neck,
    Groin,
    UpperLeg_L,
    UpperLeg_R,
    LowerLeg_L,
    LowerLeg_R,
    Foot_L,
    Foot_R,
    Back,
    MAX;

    public int index() {
        return this.ordinal();
    }

    public static BloodBodyPartType FromIndex(int index) {
        return index >= 0 && index < values().length ? values()[index] : MAX;
    }
}
