package zombie.characterTextures;

import java.util.ArrayList;

public enum BloodClothingType {
    Apron,
    ShirtNoSleeves,
    JumperNoSleeves,
    Shirt,
    ShirtLongSleeves,
    Jumper,
    Jacket,
    LongJacket,
    ShortsShort,
    Trousers,
    Shoes,
    FullHelmet,
    Bag,
    Hands,
    Head,
    Neck,
    Groin,
    UpperBody,
    LowerBody,
    LowerLegs,
    UpperLegs,
    LowerArms,
    UpperArms,
    Hand_L,
    Hand_R,
    ForeArm_L,
    ForeArm_R,
    UpperArm_L,
    UpperArm_R,
    UpperLeg_L,
    UpperLeg_R,
    LowerLeg_L,
    LowerLeg_R,
    Foot_L,
    Foot_R;

    public static ArrayList<BloodBodyPartType> getCoveredParts(ArrayList<BloodClothingType> bloodClothingType) {
        return new ArrayList<>();
    }
}
