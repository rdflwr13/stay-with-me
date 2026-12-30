package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;

@Patch(className = "zombie.characters.IsoGameCharacter", methodName = "updateBandages", isAdvice = true)
public final class Patch_UpdateBandages {
    public static volatile boolean bound;

    private Patch_UpdateBandages() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoGameCharacter self) {
        if (self == null || !CompanionInjury.isCompanion(self)) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX
                + "patch active on zombie.characters.IsoGameCharacter.updateBandages (companion skip)");
        }
        return true;
    }
}
