package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

@Patch(className = "zombie.characters.IsoZombie", methodName = "shouldDoFenceLunge", isAdvice = true, strictMatch = true)
public final class Patch_FenceLunge {
    public static volatile boolean bound;
    public static volatile int suppressedCount;
    public static volatile long lastSuppressedLog;

    private Patch_FenceLunge() {
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie self, @Patch.Return(readOnly = false) boolean ret) {
        if (self == null || !ret) {
            return;
        }
        if (!(self.getTarget() instanceof IsoZombie)) {
            return;
        }
        ret = false;
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.shouldDoFenceLunge (zombie target)");
        }
        suppressedCount++;
        long now = System.currentTimeMillis();
        if (suppressedCount <= 5 || now - lastSuppressedLog >= 5000L) {
            lastSuppressedLog = now;
            System.out.println(SwmZombieTarget.PREFIX + "suppressed fence/window lunge for zombie target (count=" + suppressedCount + ")");
        }
    }
}
