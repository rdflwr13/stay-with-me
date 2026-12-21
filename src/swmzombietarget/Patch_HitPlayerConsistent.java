package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;
import zombie.network.IConnection;
import zombie.network.fields.hit.Player;

@Patch(className = "zombie.network.fields.hit.Player", methodName = "isConsistent", isAdvice = true)
public final class Patch_HitPlayerConsistent {
    public static volatile boolean bound;

    private Patch_HitPlayerConsistent() {
    }

    @Patch.OnExit
    public static void exit(@Patch.This Player self, @Patch.Argument(0) IConnection connection,
            @Patch.Return(readOnly = false) boolean ret) {
        if (self == null || ret) {
            return;
        }
        if (self.getCharacter() instanceof IsoZombie) {
            ret = true;
            if (!bound) {
                bound = true;
                System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.fields.hit.Player.isConsistent (companion target)");
            }
        }
    }
}
