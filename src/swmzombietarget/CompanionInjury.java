package swmzombietarget;

import java.util.ArrayList;
import java.util.WeakHashMap;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.GameTime;
import zombie.SandboxOptions;
import zombie.Lua.LuaManager;
import zombie.characterTextures.BloodBodyPartType;
import zombie.characterTextures.BloodClothingType;
import zombie.characters.BodyDamage.BodyDamage;
import zombie.characters.BodyDamage.BodyPart;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.core.random.Rand;
import zombie.core.skinnedmodel.visual.ItemVisual;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.Clothing;
import zombie.scripting.objects.CharacterTrait;
import zombie.scripting.objects.Item;

@Exposer.LuaClass(name = "CompanionInjury")
public final class CompanionInjury {
    public static final String PREFIX = SwmZombieTarget.PREFIX;
    public static final int PART_COUNT = BodyPartType.ToIndex(BodyPartType.MAX);

    private static final Object CACHE_LOCK = new Object();
    private static final WeakHashMap<IsoGameCharacter, BodyDamage> CACHE = new WeakHashMap<>();
    private static boolean creating;

    private static final Object ROLL_LOCK = new Object();
    private static long rollSeq;
    private static boolean rollSet;
    private static String lastKind = "NONE";
    private static int lastPartIndex = -1;
    private static boolean lastBlocked;
    private static boolean lastNoHit;
    private static String lastHitReaction = "";
    private static String lastDotSide = "";
    private static float lastDamage;
    private static int lastPainType;

    private static volatile int tickErrorCount;

    private CompanionInjury() {
    }

    public static IsoZombie currentCompanion() {
        KahluaTable env = LuaManager.env;
        if (env == null) {
            return null;
        }
        Object bridge = env.rawget("Bridge");
        if (!(bridge instanceof KahluaTable)) {
            return null;
        }
        Object body = ((KahluaTable) bridge).rawget("body");
        return body instanceof IsoZombie ? (IsoZombie) body : null;
    }

    public static boolean isCompanion(IsoGameCharacter c) {
        if (c == null) {
            return false;
        }
        KahluaTable env = LuaManager.env;
        if (env == null) {
            return false;
        }
        Object bridge = env.rawget("Bridge");
        if (!(bridge instanceof KahluaTable)) {
            return false;
        }
        Object body = ((KahluaTable) bridge).rawget("body");
        return body == c;
    }

    public static boolean isCompanionPart(BodyPart bodyPart) {
        return bodyPart != null && isCompanion(bodyPart.getParentChar());
    }

    public static BodyDamage bodyDamageFor(IsoGameCharacter companion) {
        if (companion == null) {
            return null;
        }
        synchronized (CACHE_LOCK) {
            BodyDamage existing = CACHE.get(companion);
            if (existing != null) {
                return existing;
            }
            if (creating) {
                return null;
            }
            creating = true;
            try {
                BodyDamage created = new BodyDamage(companion);
                CACHE.put(companion, created);
                System.out.println(PREFIX + "attached companion BodyDamage (body=" + companion + ")");
                return created;
            } catch (Throwable t) {
                System.out.println(PREFIX + "companion BodyDamage attach failed: " + t);
                return null;
            } finally {
                creating = false;
            }
        }
    }

    public static void recordRoll(SwmZombieTarget.DamageRoll roll) {
        if (roll == null) {
            return;
        }
        synchronized (ROLL_LOCK) {
            rollSeq++;
            rollSet = true;
            lastKind = roll.woundKind == null ? "NONE" : roll.woundKind;
            lastPartIndex = roll.partIndex;
            lastBlocked = roll.blocked;
            lastNoHit = roll.noHit;
            lastHitReaction = roll.hitReaction == null ? "" : roll.hitReaction;
            lastDotSide = roll.dotSide == null ? "" : roll.dotSide;
            lastDamage = roll.damage;
            lastPainType = roll.painType;
        }
    }

    public static void tick(BodyDamage bodyDamage) {
        if (bodyDamage == null) {
            return;
        }
        try {
            ArrayList<BodyPart> parts = bodyDamage.getBodyParts();
            if (parts == null) {
                return;
            }
            for (int i = 0; i < parts.size(); i++) {
                BodyPart part = parts.get(i);
                if (part != null) {
                    part.DamageUpdate();
                }
            }
            propagateInfection(bodyDamage);
            bodyDamage.calculateOverallHealth();
        } catch (Throwable t) {
            if (tickErrorCount < 3) {
                tickErrorCount++;
                System.out.println(PREFIX + "companion tick error: " + t);
            }
        }
    }

    private static void propagateInfection(BodyDamage bodyDamage) {
        if (bodyDamage.getOverallBodyHealth() == 0.0F) {
            return;
        }
        int mortality = mortality();
        if (!bodyDamage.isInfected()) {
            for (int i = 0; i < PART_COUNT; i++) {
                if (bodyDamage.IsInfected(i)) {
                    bodyDamage.setInfected(true);
                    if (bodyDamage.IsFakeInfected(i)) {
                        bodyDamage.DisableFakeInfection(i);
                        bodyDamage.setIsFakeInfected(false);
                        bodyDamage.setReduceFakeInfection(false);
                    }
                }
            }
            if (bodyDamage.isInfected() && bodyDamage.getInfectionTime() < 0.0F && mortality != 7) {
                float now = 0.0F;
                try {
                    now = (float) GameTime.getInstance().getWorldAgeHours();
                } catch (Throwable ignored) {
                    now = 0.0F;
                }
                bodyDamage.setInfectionTime(now);
                bodyDamage.setInfectionMortalityDuration(mortalityDuration(bodyDamage.getParentChar(), mortality));
            }
        }
        if (!bodyDamage.isInfected() && !bodyDamage.isIsFakeInfected()) {
            for (int i = 0; i < PART_COUNT; i++) {
                if (bodyDamage.IsFakeInfected(i)) {
                    bodyDamage.setIsFakeInfected(true);
                    break;
                }
            }
        }
    }

    private static int mortality() {
        try {
            SandboxOptions options = SandboxOptions.instance;
            if (options != null && options.lore != null && options.lore.mortality != null) {
                return options.lore.mortality.getValue();
            }
        } catch (Throwable ignored) {
        }
        return 2;
    }

    private static float mortalityDuration(IsoGameCharacter chr, int mortality) {
        float del = 1.0F;
        try {
            if (chr != null && chr.hasTrait(CharacterTrait.RESILIENT)) {
                del = 1.25F;
            }
            if (chr != null && chr.hasTrait(CharacterTrait.PRONE_TO_ILLNESS)) {
                del = 0.75F;
            }
        } catch (Throwable ignored) {
        }
        switch (mortality) {
            case 1:
                return 0.0F;
            case 2:
                return Rand.Next(0.0F, 30.0F) / 3600.0F * del;
            case 3:
                return Rand.Next(0.5F, 1.0F) / 60.0F * del;
            case 4:
                return Rand.Next(3.0F, 12.0F) * del;
            case 5:
                return Rand.Next(2.0F, 3.0F) * 24.0F * del;
            case 6:
                return Rand.Next(1.0F, 2.0F) * 7.0F * 24.0F * del;
            default:
                return -1.0F;
        }
    }

    public static void applyClothing(IsoZombie companion, SwmZombieTarget.DamageRoll roll) {
        if (companion == null || roll == null || roll.noHit) {
            return;
        }
        int index = roll.partIndex;
        if (index < 0 || index >= PART_COUNT) {
            return;
        }
        BloodBodyPartType bpt = BloodBodyPartType.FromIndex(index);
        boolean scratch = !"BITE".equals(roll.woundKind);
        ItemVisual itemHit = findOuterItemVisual(companion, bpt);
        InventoryItem item = itemHit == null ? null : itemHit.getInventoryItem();
        String itemName = "none";
        int condBefore = -1;
        if (item != null) {
            itemName = item.getFullType();
            condBefore = item.getCondition();
        }
        boolean added = false;
        try {
            if (!roll.blocked) {
                added = companion.addHole(bpt, true);
            } else {
                float baseDef = 0.0F;
                if (item instanceof Clothing clothing) {
                    baseDef = Math.max(30.0F, 100.0F - clothing.getDefForPart(bpt, !scratch, false) / 1.5F);
                }
                if (Rand.Next(100) < baseDef) {
                    added = companion.addHole(bpt);
                }
            }
        } catch (Throwable t) {
            System.out.println(PREFIX + "clothing damage failed: " + t);
        }
        int condAfter = -1;
        if (item != null) {
            try {
                condAfter = item.getCondition();
            } catch (Throwable ignored) {
            }
        }
        if (added) {
            invokeSfx("ZombieRipClothing");
        }
        System.out.println(PREFIX + "clothing: part=" + BodyPartType.FromIndex(index).name()
            + " blocked=" + roll.blocked + " added=" + added + " item=" + itemName
            + " condBefore=" + condBefore + " condAfter=" + condAfter);
    }

    private static ItemVisual findOuterItemVisual(IsoGameCharacter companion, BloodBodyPartType bpt) {
        ItemVisual itemHit = null;
        try {
            ItemVisuals visuals = new ItemVisuals();
            companion.getItemVisuals(visuals);
            for (int i = visuals.size() - 1; i >= 0; i--) {
                ItemVisual itemVisual = visuals.get(i);
                Item scriptItem = itemVisual.getScriptItem();
                if (scriptItem == null) {
                    continue;
                }
                ArrayList<BloodClothingType> types = scriptItem.getBloodClothingType();
                if (types == null) {
                    continue;
                }
                ArrayList<BloodBodyPartType> covered = BloodClothingType.getCoveredParts(types);
                for (int j = 0; j < covered.size(); j++) {
                    if (covered.get(j) == bpt) {
                        itemHit = itemVisual;
                        break;
                    }
                }
                if (itemHit != null) {
                    break;
                }
            }
        } catch (Throwable t) {
            return null;
        }
        return itemHit;
    }

    private static void invokeSfx(String name) {
        try {
            KahluaTable env = LuaManager.env;
            if (env != null && env.rawget("SWMZombieTargetSfx") != null) {
                LuaManager.call("SWMZombieTargetSfx", name);
            }
        } catch (Throwable t) {
            System.out.println(PREFIX + "sfx callback failed: " + t);
        }
    }

    public static void applyWound(IsoZombie companion, SwmZombieTarget.DamageRoll roll) {
        if (companion == null || roll == null || roll.noHit || roll.blocked) {
            return;
        }
        int index = roll.partIndex;
        if (index < 0 || index >= PART_COUNT) {
            return;
        }
        String kind = roll.woundKind == null ? "NONE" : roll.woundKind;
        if ("NONE".equals(kind) || kind.isEmpty()) {
            return;
        }
        BodyDamage bd = bodyDamageFor(companion);
        if (bd == null) {
            return;
        }
        boolean applied = applyWoundKind(companion, bd, index, kind, true);
        if (applied) {
            BodyPart part = partAt(bd, index);
            System.out.println(PREFIX + "injury applied: part=" + BodyPartType.FromIndex(index).name()
                + " kind=" + kind + " flags=" + flagsString(part));
        }
    }

    private static boolean applyWoundKind(IsoZombie companion, BodyDamage bd, int index, String kind, boolean fx) {
        BloodBodyPartType bpt = BloodBodyPartType.FromIndex(index);
        try {
            if ("SCRATCH".equals(kind)) {
                bd.SetScratched(index, true);
                if (fx) {
                    companion.addBlood(bpt, true, false, true);
                }
                return true;
            }
            if ("LACERATION".equals(kind)) {
                bd.SetCut(index, true);
                if (fx) {
                    companion.addBlood(bpt, true, false, true);
                }
                return true;
            }
            if ("BITE".equals(kind)) {
                bd.SetBitten(index, true);
                if (fx) {
                    companion.addBlood(bpt, false, true, true);
                    companion.splatBloodFloorBig();
                }
                return true;
            }
        } catch (Throwable t) {
            System.out.println(PREFIX + "wound apply failed: " + t);
        }
        return false;
    }

    private static BodyPart partAt(BodyDamage bd, int index) {
        try {
            ArrayList<BodyPart> parts = bd.getBodyParts();
            if (parts != null && index >= 0 && index < parts.size()) {
                return parts.get(index);
            }
        } catch (Throwable ignored) {
        }
        return null;
    }

    private static String flagsString(BodyPart p) {
        if (p == null) {
            return "none";
        }
        try {
            return "bitten=" + p.bitten() + ",scratched=" + p.scratched() + ",cut=" + p.isCut()
                + ",deep=" + p.isDeepWounded() + ",bleeding=" + p.bleeding() + ",bandaged=" + p.bandaged()
                + ",infectedWound=" + p.isInfectedWound() + ",stitched=" + p.stitched();
        } catch (Throwable t) {
            return "error";
        }
    }

    @LuaMethod
    public static KahluaTable lastRoll() {
        KahluaTable table = newTable();
        if (table == null) {
            return null;
        }
        synchronized (ROLL_LOCK) {
            table.rawset("seq", (double) rollSeq);
            table.rawset("set", rollSet);
            table.rawset("kind", lastKind);
            table.rawset("woundKind", lastKind);
            table.rawset("partIndex", (double) lastPartIndex);
            table.rawset("part", partName(lastPartIndex));
            table.rawset("blocked", lastBlocked);
            table.rawset("noHit", lastNoHit);
            table.rawset("hitReaction", lastHitReaction);
            table.rawset("dotSide", lastDotSide);
            table.rawset("damage", (double) lastDamage);
            table.rawset("painType", (double) lastPainType);
        }
        return table;
    }

    @LuaMethod
    public static KahluaTable injuries() {
        KahluaTable out = newTable();
        if (out == null) {
            return null;
        }
        IsoZombie companion = currentCompanion();
        BodyDamage bd = companion == null ? null : bodyDamageFor(companion);
        if (bd == null) {
            return out;
        }
        ArrayList<BodyPart> parts = bd.getBodyParts();
        if (parts == null) {
            return out;
        }
        for (int i = 0; i < parts.size() && i < PART_COUNT; i++) {
            BodyPart p = parts.get(i);
            if (p == null || !partHasState(p)) {
                continue;
            }
            KahluaTable row = partTable(p, i);
            if (row != null) {
                out.rawset(partName(i), row);
            }
        }
        return out;
    }

    @LuaMethod
    public static String describe() {
        IsoZombie companion = currentCompanion();
        BodyDamage bd = companion == null ? null : bodyDamageFor(companion);
        if (bd == null) {
            return "none";
        }
        ArrayList<BodyPart> parts = bd.getBodyParts();
        if (parts == null) {
            return "none";
        }
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < parts.size() && i < PART_COUNT; i++) {
            BodyPart p = parts.get(i);
            if (p == null) {
                continue;
            }
            String tokens = describeTokens(p);
            if (tokens.isEmpty()) {
                continue;
            }
            if (out.length() > 0) {
                out.append(' ');
            }
            out.append(partName(i)).append(':').append(tokens);
        }
        return out.length() == 0 ? "clean" : out.toString();
    }

    @LuaMethod
    public static String testInjure(String part, String kind) {
        KahluaTable env = LuaManager.env;
        if (env == null || !(env.rawget("SWMZombieTargetTest") instanceof KahluaTable)) {
            return "disabled: SWMZombieTargetTest missing";
        }
        IsoZombie companion = currentCompanion();
        if (companion == null) {
            return "no companion";
        }
        BodyDamage bd = bodyDamageFor(companion);
        if (bd == null) {
            return "no body damage";
        }
        BodyPartType type = BodyPartType.FromString(part == null ? "" : part);
        int index = BodyPartType.ToIndex(type);
        if (type == BodyPartType.MAX || index < 0 || index >= PART_COUNT) {
            return "bad part " + part;
        }
        String k = kind == null ? "NONE" : kind.toUpperCase();
        boolean applied = false;
        try {
            if ("SCRATCH".equals(k) || "LACERATION".equals(k) || "BITE".equals(k)) {
                applied = applyWoundKind(companion, bd, index, k, true);
            } else if ("DEEP_SHARD".equals(k)) {
                BodyPart p = partAt(bd, index);
                if (p != null) {
                    p.generateDeepShardWound();
                    applied = true;
                }
            } else if ("DEEP_BULLET".equals(k)) {
                BodyPart p = partAt(bd, index);
                if (p != null) {
                    p.generateDeepWound();
                    p.setHaveBullet(true, 0);
                    applied = true;
                }
            } else if ("NONE".equals(k) || "CLEAN".equals(k)) {
                bd.RestoreToFullHealth();
                applied = true;
            }
        } catch (Throwable t) {
            return "error " + t;
        }
        if (!applied) {
            return "unknown kind " + kind;
        }
        BodyPart p = partAt(bd, index);
        System.out.println(PREFIX + "testInjure: part=" + type.name() + " kind=" + k + " flags=" + flagsString(p));
        return "ok " + type.name() + " " + k;
    }

    private static boolean partHasState(BodyPart p) {
        try {
            return p.HasInjury() || p.scratched() || p.isCut() || p.isDeepWounded() || p.bitten()
                || p.bleeding() || p.bandaged() || p.stitched() || p.haveGlass() || p.haveBullet()
                || p.isInfectedWound() || p.IsInfected() || p.IsFakeInfected()
                || p.getScratchTime() > 0.0F || p.getCutTime() > 0.0F || p.getBiteTime() > 0.0F
                || p.getDeepWoundTime() > 0.0F || p.getBleedingTime() > 0.0F || p.getBandageLife() > 0.0F
                || p.getStitchTime() > 0.0F || p.getAlcoholLevel() > 0.0F || p.getBurnTime() > 0.0F
                || p.getFractureTime() > 0.0F || p.getSplintFactor() > 0.0F;
        } catch (Throwable t) {
            return false;
        }
    }

    private static KahluaTable partTable(BodyPart p, int index) {
        KahluaTable row = newTable();
        if (row == null) {
            return null;
        }
        try {
            row.rawset("part", partName(index));
            row.rawset("index", (double) index);
            row.rawset("bitten", p.bitten());
            row.rawset("scratched", p.scratched());
            row.rawset("cut", p.isCut());
            row.rawset("deep", p.isDeepWounded());
            row.rawset("bleeding", p.bleeding());
            row.rawset("bandaged", p.bandaged());
            row.rawset("stitched", p.stitched());
            row.rawset("infectedWound", p.isInfectedWound());
            row.rawset("infected", p.IsInfected());
            row.rawset("fakeInfected", p.IsFakeInfected());
            row.rawset("glass", p.haveGlass());
            row.rawset("bullet", p.haveBullet());
            row.rawset("injury", p.HasInjury());
            row.rawset("scratchTime", (double) p.getScratchTime());
            row.rawset("cutTime", (double) p.getCutTime());
            row.rawset("biteTime", (double) p.getBiteTime());
            row.rawset("deepWoundTime", (double) p.getDeepWoundTime());
            row.rawset("bleedTime", (double) p.getBleedingTime());
            row.rawset("bandageLife", (double) p.getBandageLife());
            row.rawset("stitchTime", (double) p.getStitchTime());
            row.rawset("alcoholLevel", (double) p.getAlcoholLevel());
            row.rawset("woundInfectionLevel", (double) p.getWoundInfectionLevel());
            row.rawset("health", (double) p.getHealth());
            row.rawset("bandageType", p.getBandageType() == null ? "" : p.getBandageType());
        } catch (Throwable t) {
            return null;
        }
        return row;
    }

    private static String describeTokens(BodyPart p) {
        ArrayList<String> flags = new ArrayList<>();
        try {
            if (p.bitten()) flags.add("bite");
            if (p.isDeepWounded()) flags.add("deep");
            if (p.isCut()) flags.add("cut");
            if (p.scratched()) flags.add("scratch");
            if (p.bleeding()) flags.add("bleeding");
            if (p.haveGlass()) flags.add("glass");
            if (p.haveBullet()) flags.add("bullet");
            if (p.getFractureTime() > 0.0F && p.getSplintFactor() == 0.0F) flags.add("fracture");
            if (p.getBurnTime() > 0.0F) flags.add("burn");
            if (p.isInfectedWound()) flags.add("infected");
            if (p.getAlcoholLevel() > 0.0F) flags.add("alcohol");
            if (p.stitched()) flags.add("stitched");
            if (p.getSplintFactor() > 0.0F) flags.add("splint");
            if (p.bandaged()) flags.add(p.isBandageDirty() ? "dirty-bandage" : "bandaged");
        } catch (Throwable ignored) {
        }
        return String.join("+", flags);
    }

    private static KahluaTable newTable() {
        try {
            return LuaManager.platform == null ? null : LuaManager.platform.newTable();
        } catch (Throwable t) {
            return null;
        }
    }

    private static String partName(int index) {
        if (index < 0 || index >= PART_COUNT) {
            return "?";
        }
        return BodyPartType.FromIndex(index).name();
    }
}
