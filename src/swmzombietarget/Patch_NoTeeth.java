package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

@Patch(className = "zombie.characters.IsoZombie", methodName = "isNoTeeth", isAdvice = true, strictMatch = true)
public final class Patch_NoTeeth {
    public static volatile boolean bound;

    private Patch_NoTeeth() {
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie self, @Patch.Return(readOnly = false) boolean ret) {
        if (self == null || ret) {
            return;
        }
        if (self.getTarget() instanceof IsoZombie) {
            ret = true;
            if (!bound) {
                bound = true;
                System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.isNoTeeth (zombie target)");
            }
        }
    }
}
