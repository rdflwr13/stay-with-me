package swmsleepfix;

import java.util.Stack;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.iso.IsoMovingObject;

@Patch(className = "zombie.characters.IsoPlayer", methodName = "updateLOS", isAdvice = true, strictMatch = true)
public final class Patch_UpdateLOS {
    public static final String PREFIX = "[SWM Sleep Fix] ";
    public static final ThreadLocal<Boolean> WAS_IN_LAST = new ThreadLocal<Boolean>();

    public static volatile boolean disabled;

    private Patch_UpdateLOS() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.This IsoPlayer self) {
        if (disabled || self == null) {
            WAS_IN_LAST.remove();
            return;
        }
        IsoZombie companion = SwmSleepCounts.resolveCompanion();
        if (companion == null) {
            WAS_IN_LAST.remove();
            return;
        }
        try {
            Stack<IsoMovingObject> last = self.getLastSpotted();
            WAS_IN_LAST.set(last != null && last.contains(companion));
        } catch (Throwable t) {
            WAS_IN_LAST.remove();
            disable(t);
        }
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoPlayer self) {
        Boolean was = WAS_IN_LAST.get();
        WAS_IN_LAST.remove();
        if (disabled || self == null) {
            return;
        }
        IsoZombie companion = SwmSleepCounts.resolveCompanion();
        if (companion == null) {
            return;
        }
        SwmSleepCounts.exclude(self, companion, was != null && was.booleanValue());
    }

    public static void disable(Throwable t) {
        if (disabled) {
            return;
        }
        disabled = true;
        System.out.println(PREFIX + "disabled: " + t);
    }
}
