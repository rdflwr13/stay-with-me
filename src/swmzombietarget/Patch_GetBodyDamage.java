package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.BodyDamage.BodyDamage;
import zombie.characters.IsoGameCharacter;

@Patch(className = "zombie.characters.IsoGameCharacter", methodName = "getBodyDamage", isAdvice = true)
public final class Patch_GetBodyDamage {
    public static volatile boolean bound;

    private Patch_GetBodyDamage() {
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoGameCharacter self,
            @Patch.Return(readOnly = false) BodyDamage ret) {
        if (self == null || !CompanionInjury.isCompanion(self)) {
            return;
        }
        BodyDamage attached = CompanionInjury.bodyDamageFor(self);
        if (attached == null) {
            return;
        }
        ret = attached;
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX
                + "patch active on zombie.characters.IsoGameCharacter.getBodyDamage (companion BodyDamage)");
        }
    }
}
