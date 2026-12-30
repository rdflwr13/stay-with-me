package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.core.math.PZMath;
import zombie.core.random.Rand;
import zombie.core.skinnedmodel.advancedanimation.AnimEvent;
import zombie.iso.IsoGridSquare;
import zombie.iso.LosUtil;
import zombie.network.GameClient;

@Patch(className = "zombie.ai.states.AttackState", methodName = "animEvent", isAdvice = true)
public final class Patch_AttackAnimEvent {
    public static volatile boolean bound;
    public static volatile int rollCount;
    public static volatile int successCount;
    public static volatile int failCount;
    public static volatile long lastRollLog;
    public static volatile int rejectCount;
    public static volatile long lastRejectLog;

    private Patch_AttackAnimEvent() {
    }

    public static String contactRejectReason(IsoZombie z, IsoZombie companion) {
        if (companion == null || companion.isDead() || companion.isOnFloor()) {
            return "target_state";
        }
        IsoGridSquare zSquare = z.getCurrentSquare();
        IsoGridSquare cSquare = companion.getSquare();
        if (zSquare == null || cSquare == null) {
            return "no_square";
        }
        float maxDist = z.crawling ? 1.3f : 1.0f;
        if (z.DistTo(companion) > maxDist) {
            return "distance";
        }
        if (Math.abs(z.getZ() - companion.getZ()) >= 0.2f) {
            return "z";
        }
        LosUtil.TestResults los = LosUtil.lineClear(
            z.getCell(),
            PZMath.fastfloor(z.getX()),
            PZMath.fastfloor(z.getY()),
            PZMath.fastfloor(z.getZ()),
            PZMath.fastfloor(companion.getX()),
            PZMath.fastfloor(companion.getY()),
            PZMath.fastfloor(companion.getZ()),
            false);
        if (los == LosUtil.TestResults.Blocked || los == LosUtil.TestResults.ClearThroughClosedDoor) {
            return "los";
        }
        if (cSquare.isSomethingTo(zSquare)) {
            return "square";
        }
        return null;
    }

    public static void logContactReject(IsoZombie z, IsoZombie companion, String reason) {
        rejectCount++;
        long now = System.currentTimeMillis();
        if (rejectCount > 5 && now - lastRejectLog < 5000L) {
            return;
        }
        lastRejectLog = now;
        float dist = z.DistTo(companion);
        float dz = Math.abs(z.getZ() - companion.getZ());
        System.out.println(SwmZombieTarget.PREFIX + "contact reject: reason=" + reason
            + " dist=" + String.format("%.2f", dist)
            + " dz=" + String.format("%.2f", dz)
            + " (rejects=" + rejectCount + ")");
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
        String reject = contactRejectReason(z, companion);
        if (reject != null) {
            logContactReject(z, companion, reject);
            return;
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
        companion.setHitReaction("BiteDefended");
        z.setHitReaction("BiteDefended");
        if (GameClient.client) {
            GameClient.sendZombieHit(z, null, false, null, -1);
        }
    }

    public static void applyFailure(IsoZombie companion, IsoZombie z) {
        if (companion == null) {
            return;
        }
        if (z != null) {
            String hitReaction = z.getVariableString("PlayerHitReaction");
            SwmZombieTarget.DamageRoll roll = SwmZombieTarget.rollDamage(companion, z, hitReaction);
            SwmZombieTarget.logDamageRoll(roll);
            CompanionInjury.recordRoll(roll);
            if (!roll.noHit) {
                companion.setAttackedBy(z);
                companion.setHitFromBehind("BEHIND".equals(roll.dotSide));
                companion.setHitReaction(roll.hitReaction);
                CompanionInjury.applyClothing(companion, roll);
                CompanionInjury.applyWound(companion, roll);
            }
            notifyDefenseFail(z, roll);
        }
    }

    private static void notifyDefenseFail(IsoZombie z, SwmZombieTarget.DamageRoll roll) {
        KahluaTable env = LuaManager.env;
        if (env == null || env.rawget("SWMZombieTargetDefenseFail") == null) {
            return;
        }
        String biteSound = "";
        if ("BITE".equals(roll.woundKind)) {
            if (roll.partIndex == BodyPartType.ToIndex(BodyPartType.Neck)) {
                biteSound = "NeckBite";
            } else if (z != null) {
                biteSound = z.getBiteSoundName();
            }
            if (biteSound == null) {
                biteSound = "";
            }
        }
        KahluaTable info = LuaManager.platform.newTable();
        info.rawset("woundKind", roll.woundKind);
        info.rawset("blocked", roll.blocked);
        info.rawset("noHit", roll.noHit);
        info.rawset("partIndex", roll.partIndex);
        info.rawset("dotSide", roll.dotSide);
        info.rawset("hitReaction", roll.hitReaction);
        info.rawset("biteSound", biteSound);
        info.rawset("damage", roll.damage);
        info.rawset("painType", roll.painType);
        LuaManager.call("SWMZombieTargetDefenseFail", info);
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
