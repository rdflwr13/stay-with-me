package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.BodyDamage.BodyDamage;

@Patch(className = "zombie.characters.BodyDamage.BodyDamage", methodName = "ReduceGeneralHealth", isAdvice = true)
public final class Patch_BodyDamageHealth {
    public static volatile boolean bound;

    private Patch_BodyDamageHealth() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This BodyDamage self, @Patch.Argument(0) float val) {
        if (self == null || !CompanionInjury.isCompanion(self.getParentChar())) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX
                + "patch active on zombie.characters.BodyDamage.BodyDamage.ReduceGeneralHealth (companion HP skip)");
        }
        return true;
    }
}
