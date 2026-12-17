package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.GameTime;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.iso.IsoMovingObject;

@Patch(className = "zombie.characters.IsoZombie", methodName = "spotted", isAdvice = true)
public final class Patch_Spotted {
    public static volatile boolean bound;
    public static volatile boolean disabled;
    public static volatile int acquiredCount;
    public static volatile long lastAcquiredLog;
    public static volatile int failedCount;
    public static volatile long lastFailedLog;

    private Patch_Spotted() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This IsoZombie self, @Patch.Argument(0) IsoMovingObject other, @Patch.Argument(1) boolean bForced) {
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.spotted");
        }
        if (disabled || self == null || other == null || bForced) {
            return false;
        }
        if (!SwmZombieTarget.shouldDrive(self)) {
            return false;
        }
        try {
            IsoZombie companion = SwmZombieTarget.resolveCompanion();
            if (companion == null) {
                return false;
            }
            if (other == companion) {
                return handleCompanion(self, companion);
            }
            return false;
        } catch (Throwable t) {
            disable(t);
            return false;
        }
    }

    public static boolean handleCompanion(IsoZombie self, IsoZombie companion) {
        if (self == companion || self.isDead()) {
            return false;
        }
        IsoMovingObject current = self.getTarget();
        if (current == companion) {
            self.spottedLast = companion;
            updateTargetState(self, companion);
            if (self.allowRepathDelay <= 0.0f) {
                self.pathToCharacter(companion);
                SwmZombieTarget.clearPathNext(self);
                self.allowRepathDelay = 480.0f;
            }
            return true;
        }
        if (current instanceof IsoPlayer) {
            float dComp = distance(self, companion);
            float dPlayer = distance(self, current);
            if (dComp >= dPlayer) {
                return true;
            }
        }
        self.setTarget(companion);
        self.spottedLast = companion;
        updateTargetState(self, companion);
        self.allowRepathDelay = 0.0f;
        self.pathToCharacter(companion);
        SwmZombieTarget.clearPathNext(self);
        self.allowRepathDelay = 480.0f;
        if (self.getTarget() == companion) {
            acquiredCount++;
            long now = System.currentTimeMillis();
            if (acquiredCount <= 5 || now - lastAcquiredLog >= 5000L) {
                lastAcquiredLog = now;
                System.out.println(SwmZombieTarget.PREFIX + "companion target acquired on " + self + " (count=" + acquiredCount + ")");
            }
        } else {
            failedCount++;
            long now = System.currentTimeMillis();
            if (failedCount <= 5 || now - lastFailedLog >= 5000L) {
                lastFailedLog = now;
                System.out.println(SwmZombieTarget.PREFIX + "companion target direct set failed (count=" + failedCount + ")");
            }
        }
        return true;
    }

    public static float distance(IsoMovingObject a, IsoMovingObject b) {
        return Math.abs(a.getX() - b.getX()) + Math.abs(a.getY() - b.getY());
    }

    public static void updateTargetState(IsoZombie self, IsoZombie companion) {
        self.lastTargetSeenX = (int) Math.floor(companion.getX());
        self.lastTargetSeenY = (int) Math.floor(companion.getY());
        self.lastTargetSeenZ = (int) Math.floor(companion.getZ());
        self.vectorToTarget.x = companion.getX() - self.getX();
        self.vectorToTarget.y = companion.getY() - self.getY();
        self.timeSinceSeenFlesh = -1000.0f;
        self.setTargetSeenTime(self.getTargetSeenTime() + GameTime.getInstance().getRealworldSecondsSinceLastUpdate());
    }

    public static void disable(Throwable t) {
        if (!disabled) {
            disabled = true;
            System.out.println(SwmZombieTarget.PREFIX + "disabled: " + t);
        }
    }
}
