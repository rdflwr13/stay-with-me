package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;
import zombie.network.GameClient;
import zombie.network.GameServer;

@Patch(className = "zombie.characters.IsoZombie", methodName = "update", isAdvice = true, strictMatch = true)
public final class Patch_ZombieUpdate {
    public static volatile boolean bound;
    public static volatile boolean disabled;
    public static volatile boolean callLogged;
    public static volatile boolean envLogged;
    public static volatile boolean remoteSkipLogged;
    public static volatile int rangeSkipCount;
    public static volatile long lastRangeSkipLog;

    private Patch_ZombieUpdate() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.This IsoZombie self) {
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.update");
        }
        if (disabled || self == null) {
            return;
        }
        if (!envLogged) {
            envLogged = true;
            System.out.println(SwmZombieTarget.PREFIX + "env client=" + GameClient.client + " server=" + GameServer.server + " remoteZombie=" + self.isRemoteZombie());
        }
        if (!SwmZombieTarget.shouldDrive(self)) {
            if (!remoteSkipLogged) {
                remoteSkipLogged = true;
                System.out.println(SwmZombieTarget.PREFIX + "mp: skipping remote zombie targeting");
            }
            return;
        }
        try {
            IsoZombie companion = SwmZombieTarget.resolveCompanion();
            if (companion == null) {
                if (self.getTarget() instanceof IsoZombie) {
                    self.setTarget(null);
                    self.spottedLast = null;
                    SwmZombieTarget.clearPathNext(self);
                }
                return;
            }
            if (self == companion || self.isDead()) {
                return;
            }
            if (self.getCurrentSquare() == null || companion.getCurrentSquare() == null) {
                return;
            }
            if (self.getTarget() == companion) {
                self.spottedLast = companion;
                Patch_Spotted.updateTargetState(self, companion);
                if (self.allowRepathDelay <= 0.0f) {
                    self.pathToCharacter(companion);
                    SwmZombieTarget.clearPathNext(self);
                    self.allowRepathDelay = 480.0f;
                }
                return;
            }
            float dx = self.getX() - companion.getX();
            float dy = self.getY() - companion.getY();
            if (dx * dx + dy * dy > 2500.0f) {
                rangeSkipCount++;
                long now = System.currentTimeMillis();
                if (rangeSkipCount <= 3 || now - lastRangeSkipLog >= 5000L) {
                    lastRangeSkipLog = now;
                    System.out.println(SwmZombieTarget.PREFIX + "companion out of acquisition range (count=" + rangeSkipCount + ")");
                }
                return;
            }
            if (!callLogged) {
                callLogged = true;
                System.out.println(SwmZombieTarget.PREFIX + "acquisition call issued for companion");
            }
            self.spotted(companion, false);
        } catch (Throwable t) {
            disable(t);
        }
    }

    public static void disable(Throwable t) {
        if (!disabled) {
            disabled = true;
            System.out.println(SwmZombieTarget.PREFIX + "disabled: " + t);
        }
    }
}
