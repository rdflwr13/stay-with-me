package swmsleepfix;

import java.util.Stack;

import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.characters.Stats;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;
import zombie.iso.areas.IsoRoom;

public final class SwmSleepCounts {
    private static final String PREFIX = "[SWM Sleep Fix] ";

    private static volatile boolean announced;
    private static volatile boolean disabled;

    private SwmSleepCounts() {
    }

    public static IsoZombie resolveCompanion() {
        if (disabled) {
            return null;
        }
        try {
            KahluaTable env = LuaManager.env;
            Object bridge = env == null ? null : env.rawget("Bridge");
            Object body = bridge instanceof KahluaTable ? ((KahluaTable) bridge).rawget("body") : null;
            if (body instanceof IsoZombie) {
                IsoZombie zombie = (IsoZombie) body;
                if (!zombie.isDead()) {
                    return zombie;
                }
            }
            return null;
        } catch (Throwable t) {
            disable(t);
            return null;
        }
    }

    public static void exclude(IsoPlayer player, IsoZombie companion, boolean wasInLastSpotted) {
        if (disabled || player == null || companion == null) {
            return;
        }
        try {
            Stack<IsoMovingObject> spotted = player.getSpottedList();
            if (spotted == null || !spotted.contains(companion)) {
                return;
            }
            Stats stats = player.getStats();
            if (stats == null) {
                return;
            }

            float dx = companion.getX() - player.getX();
            float dy = companion.getY() - player.getY();
            float dist = (float) Math.sqrt((double) (dx * dx + dy * dy));
            IsoGridSquare playerSquare = player.getCurrentSquare();
            IsoGridSquare companionSquare = companion.getCurrentSquare();
            IsoRoom playerRoom = playerSquare == null ? null : playerSquare.getRoom();
            IsoRoom companionRoom = companionSquare == null ? null : companionSquare.getRoom();
            boolean sameRoom = playerRoom == companionRoom;
            int postVisible = stats.numVisibleZombies;
            float maxDist = postVisible > 4 ? 7f : 4f;

            boolean visiblePlusOne = companion.getZ() >= player.getZ() - 1f
                    && dist < 7f
                    && !companion.ghost
                    && !companion.isFakeDead()
                    && sameRoom;
            boolean visiblePlusTwo = dist < maxDist
                    && floor(companion.getZ()) == floor(player.getZ())
                    && !wasInLastSpotted;
            int visibleSubtract = (visiblePlusOne ? 1 : 0) + (visiblePlusTwo ? 2 : 0);
            int veryCloseSubtract = dist < 3f ? 1 : 0;

            int newVisible = Math.max(0, stats.numVisibleZombies - visibleSubtract);
            int newLastVisible = Math.max(0, stats.lastNumVisibleZombies - visibleSubtract);
            int newVeryClose = Math.max(0, stats.lastVeryCloseZombies - veryCloseSubtract);
            boolean chasing = companion.getTarget() == player;
            int currentChasing = stats.getNumChasingZombies();
            int newChasing = chasing ? Math.max(0, currentChasing - 1) : currentChasing;

            boolean changed = newVisible != stats.numVisibleZombies
                    || newLastVisible != stats.lastNumVisibleZombies
                    || newVeryClose != stats.lastVeryCloseZombies
                    || newChasing != currentChasing;
            stats.numVisibleZombies = newVisible;
            stats.lastNumVisibleZombies = newLastVisible;
            stats.lastVeryCloseZombies = newVeryClose;
            if (chasing) {
                stats.setLastNumberChasingZombies(newChasing);
            }
            if (changed && !announced) {
                announced = true;
                System.out.println(PREFIX + "companion excluded from zombie counters");
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    private static int floor(float value) {
        return (int) Math.floor(value);
    }

    private static void disable(Throwable t) {
        if (disabled) {
            return;
        }
        disabled = true;
        System.out.println(PREFIX + "disabled: " + t);
    }
}
