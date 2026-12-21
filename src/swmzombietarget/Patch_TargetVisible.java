package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

@Patch(className = "zombie.characters.IsoZombie", methodName = "isTargetVisible", isAdvice = true, strictMatch = true)
public final class Patch_TargetVisible {
    public static volatile boolean bound;

    private Patch_TargetVisible() {
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie self, @Patch.Return(readOnly = false) boolean ret) {
        if (self == null || ret) {
            return;
        }
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion != null && self.getTarget() == companion) {
            ret = true;
            if (!bound) {
                bound = true;
                System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.isTargetVisible");
            }
        }
    }
}
