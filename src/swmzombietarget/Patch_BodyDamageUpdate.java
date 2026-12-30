package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.BodyDamage.BodyDamage;

@Patch(className = "zombie.characters.BodyDamage.BodyDamage", methodName = "Update", isAdvice = true)
public final class Patch_BodyDamageUpdate {
    public static volatile boolean bound;

    private Patch_BodyDamageUpdate() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This BodyDamage self) {
        if (self == null || !CompanionInjury.isCompanion(self.getParentChar())) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX
                + "patch active on zombie.characters.BodyDamage.BodyDamage.Update (companion tick)");
        }
        CompanionInjury.tick(self);
        return true;
    }
}
