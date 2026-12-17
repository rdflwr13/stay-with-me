package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.AttackType;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.network.fields.hit.Character;
import zombie.network.fields.hit.Player;

@Patch(className = "zombie.network.fields.hit.Player", methodName = "set", isAdvice = true, strictMatch = true)
public final class Patch_HitPlayerSet {
    public static volatile boolean bound;

    private Patch_HitPlayerSet() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This Player self, @Patch.Argument(0) IsoPlayer player) {
        if (self == null || player != null) {
            return false;
        }
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null) {
            return false;
        }
        ((Character) self).set(companion);
        self.set((short)0, 0f, 0f, 0f, AttackType.NONE);
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.fields.hit.Player.set (companion target)");
        }
        return true;
    }
}
