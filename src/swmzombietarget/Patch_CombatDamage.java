package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.BodyDamage.BodyPart;

@Patch(className = "zombie.CombatManager", methodName = "applyDamage", isAdvice = true)
public final class Patch_CombatDamage {
    public static volatile boolean bound;

    private Patch_CombatDamage() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.Argument(0) BodyPart bodyPart, @Patch.Argument(1) float damageAmount) {
        if (bodyPart == null || !CompanionInjury.isCompanionPart(bodyPart)) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX
                + "patch active on zombie.CombatManager.applyDamage(BodyPart,float) (companion HP skip)");
        }
        return true;
    }
}
