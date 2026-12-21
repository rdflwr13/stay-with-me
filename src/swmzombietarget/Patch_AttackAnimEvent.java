package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.core.random.Rand;
import zombie.core.skinnedmodel.advancedanimation.AnimEvent;
import zombie.network.GameClient;

@Patch(className = "zombie.ai.states.AttackState", methodName = "animEvent", isAdvice = true)
public final class Patch_AttackAnimEvent {
    public static volatile boolean bound;
    public static volatile int rollCount;
    public static volatile int successCount;
    public static volatile int failCount;
    public static volatile long lastRollLog;

    private Patch_AttackAnimEvent() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) IsoGameCharacter owner, @Patch.Argument(3) AnimEvent event) {
        if (!(owner instanceof IsoZombie) || event == null) {
            return;
        }
        if (!"AttackCollisionCheck".equalsIgnoreCase(event.eventName)) {
            return;
        }
        IsoZombie z = (IsoZombie) owner;
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null || z.getTarget() != companion) {
            return;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.ai.states.AttackState.animEvent (defense roll)");
        }
        int surrounding = companion.getSurroundingAttackingZombies();
        boolean front = "FRONT".equals(companion.testDotSide(z));
        if (!front || z.crawling || surrounding > 3) {
            applyFailure(companion, z);
            return;
        }
        int weaponEff = SwmZombieTarget.weaponSkillEff(companion);
        int fitness = SwmZombieTarget.skillLevel("Fitness");
        int strength = SwmZombieTarget.skillLevel("Strength");
        int exhaustion = SwmZombieTarget.exhaustionTier(SwmZombieTarget.fatigue());
        int chance = SwmZombieTarget.defendChance(companion, weaponEff, fitness, strength, exhaustion, surrounding);
        int roll = Rand.Next(100);
        boolean success = roll < chance;
        if (success) {
            applySuccess(companion, z);
        } else {
            applyFailure(companion, z);
        }
        logRoll(success, chance, roll, fitness, strength, weaponEff, exhaustion, surrounding);
    }

    public static void applySuccess(IsoZombie companion, IsoZombie z) {
        companion.setAttackedBy(z);
        if (!companion.hasHitReaction()) {
            companion.setHitReaction("BiteDefended");
        }
        z.setHitReaction("BiteDefended");
        z.setHitForce(0.03f);
        z.setPlayerAttackPosition(null);
        z.setStaggerBack(true);
        if (GameClient.client) {
            GameClient.sendZombieHit(z, null, false, null, -1);
        }
    }

    public static void applyFailure(IsoZombie companion, IsoZombie z) {
        if (companion == null) {
            return;
        }
        if (!companion.hasHitReaction()) {
            companion.setHitReaction("BiteDefended");
        }
        if (z != null) {
            String hitReaction = z.getVariableString("PlayerHitReaction");
            SwmZombieTarget.DamageRoll roll = SwmZombieTarget.rollDamage(companion, z, hitReaction);
            SwmZombieTarget.logDamageRoll(roll);
        }
    }

    public static void logRoll(boolean success, int chance, int roll, int fitness, int strength, int weaponEff,
            int exhaustion, int surrounding) {
        rollCount++;
        if (success) {
            successCount++;
        } else {
            failCount++;
        }
        long now = System.currentTimeMillis();
        if (rollCount > 5 && now - lastRollLog < 5000L) {
            return;
        }
        lastRollLog = now;
        System.out.println(SwmZombieTarget.PREFIX + "defense roll: " + (success ? "success" : "fail")
            + " chance=" + chance + " roll=" + roll + " fitness=" + fitness + " strength=" + strength
            + " weaponEff=" + weaponEff + " exhaustionTier=" + exhaustion + " surrounding=" + surrounding
            + " (successes=" + successCount + " failures=" + failCount + ")");
    }
}
