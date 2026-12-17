package swmzombietarget;

import java.util.Collections;
import java.util.Set;
import java.util.WeakHashMap;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoZombie;

@Patch(className = "zombie.characters.IsoZombie", methodName = "update", isAdvice = true, strictMatch = true)
public final class Patch_AttackGuard {
    public static volatile boolean bound;
    public static volatile boolean disabled;
    public static volatile int clearedCount;
    public static volatile long lastClearedLog;
    public static volatile int dontAttackCount;
    public static volatile long lastDontAttackLog;
    public static volatile int reactionCount;
    public static volatile long lastReactionLog;

    public static final Set<IsoZombie> biteDoneSeen = Collections.synchronizedSet(
        Collections.newSetFromMap(new WeakHashMap<IsoZombie, Boolean>()));

    private Patch_AttackGuard() {
    }

    public static boolean tracks(IsoZombie self, IsoZombie companion) {
        return companion != null && self != companion && self.getTarget() == companion
            && !self.getVariableBoolean("Bandit");
    }

    @Patch.OnEnter
    public static void enter(@Patch.This IsoZombie self) {
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.characters.IsoZombie.update (attack guard)");
        }
        if (disabled || self == null) {
            return;
        }
        try {
            if (!SwmZombieTarget.shouldDrive(self)) {
                return;
            }
            IsoZombie companion = SwmZombieTarget.resolveCompanion();
            if (!tracks(self, companion)) {
                biteDoneSeen.remove(self);
                return;
            }
            if (self.getVariableBoolean("ZombieBiteDone")) {
                biteDoneSeen.add(self);
            } else {
                biteDoneSeen.remove(self);
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    @Patch.OnExit
    public static void exit(@Patch.This IsoZombie self) {
        if (disabled || self == null) {
            return;
        }
        try {
            boolean seen = biteDoneSeen.remove(self);
            if (!SwmZombieTarget.shouldDrive(self)) {
                return;
            }
            IsoZombie companion = SwmZombieTarget.resolveCompanion();
            if (!tracks(self, companion)) {
                return;
            }
            long now = System.currentTimeMillis();
            if (companion.isZombiesDontAttack()) {
                companion.setZombiesDontAttack(false);
                dontAttackCount++;
                if (dontAttackCount <= 3 || now - lastDontAttackLog >= 5000L) {
                    lastDontAttackLog = now;
                    System.out.println(SwmZombieTarget.PREFIX + "cleared zombies-dont-attack on companion (count=" + dontAttackCount + ")");
                }
            }
            String reaction = companion.getVariableString("ZombieHitReaction");
            if (reaction == null || reaction.isEmpty()) {
                companion.setVariable("ZombieHitReaction", "Chainsaw");
                reactionCount++;
                if (reactionCount <= 3 || now - lastReactionLog >= 5000L) {
                    lastReactionLog = now;
                    System.out.println(SwmZombieTarget.PREFIX + "restored companion ZombieHitReaction=Chainsaw (count=" + reactionCount + ")");
                }
            }
            if (!self.getVariableBoolean("ZombieBiteDone")) {
                return;
            }
            String state = self.getActionStateName();
            boolean inAttack = "attack".equals(state) || "attack-network".equals(state);
            if (seen && inAttack) {
                return;
            }
            self.clearVariable("ZombieBiteDone");
            clearedCount++;
            if (clearedCount <= 5 || now - lastClearedLog >= 5000L) {
                lastClearedLog = now;
                System.out.println(SwmZombieTarget.PREFIX + "cleared premature ZombieBiteDone on " + self + " (count=" + clearedCount + ")");
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    public static void disable(Throwable t) {
        if (!disabled) {
            disabled = true;
            System.out.println(SwmZombieTarget.PREFIX + "attack guard disabled: " + t);
        }
    }
}
