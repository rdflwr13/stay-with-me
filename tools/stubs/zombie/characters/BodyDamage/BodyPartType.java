package zombie.characters.BodyDamage;

public enum BodyPartType {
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
    MAX;

    public static int ToIndex(BodyPartType bpt) {
        return bpt != null ? bpt.ordinal() : 0;
    }

    public static BodyPartType FromIndex(int index) {
        return index >= 0 && index < values().length ? values()[index] : MAX;
    }

    public static BodyPartType FromString(String str) {
        if (str == null) {
            return MAX;
        }
        for (BodyPartType value : values()) {
            if (value.name().equalsIgnoreCase(str)) {
                return value;
            }
        }
        return MAX;
    }
}
