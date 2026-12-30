package swmzombietarget;

import se.krka.kahlua.vm.KahluaTable;
import zombie.SandboxOptions;
import zombie.Lua.LuaManager;
import zombie.characters.BodyDamage.BodyPartType;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.characters.skills.PerkFactory;
import zombie.core.random.Rand;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.pathfind.PathFindBehavior2;
import zombie.scripting.objects.CharacterTrait;
import zombie.scripting.objects.WeaponCategory;

public final class SwmZombieTarget {
    public static final String PREFIX = "[SWM Zombie Target] ";

    private SwmZombieTarget() {
    }

    public static IsoZombie resolveCompanion() {
        KahluaTable env = LuaManager.env;
        Object bridge = env == null ? null : env.rawget("Bridge");
        Object body = bridge instanceof KahluaTable ? ((KahluaTable) bridge).rawget("body") : null;
        if (body instanceof IsoZombie) {
            IsoZombie z = (IsoZombie) body;
            return z.isDead() ? null : z;
        }
        return null;
    }

    public static boolean shouldDrive(IsoZombie self) {
        if (self == null) {
            return false;
        }
        if (GameServer.server) {
            return true;
        }
        if (!GameClient.client) {
            return true;
        }
        return !self.isRemoteZombie();
    }

    public static void pathToCompanion(IsoZombie self, IsoZombie companion) {
        self.allowRepathDelay = 0.0f;
        self.pathToLocationF(companion.getX(), companion.getY(), companion.getZ());
        clearPathNext(self);
        self.allowRepathDelay = 30.0f;
    }

    public static void clearPathNext(IsoZombie self) {
        PathFindBehavior2 pfb = self.getPathFindBehavior2();
        if (pfb != null) {
            pfb.pathNextIsSet = false;
        }
    }

    public static double readLuaNumber(KahluaTable table, String key) {
        if (table == null || key == null) {
            return 0.0;
        }
        Object value = table.rawget(key);
        if (value instanceof Number) {
            return ((Number) value).doubleValue();
        }
        return 0.0;
    }

    public static double skillXp(String key) {
        KahluaTable env = LuaManager.env;
        if (env == null || key == null) {
            return 0.0;
        }
        Object bridge = env.rawget("Bridge");
        if (!(bridge instanceof KahluaTable)) {
            return 0.0;
        }
        Object store = ((KahluaTable) bridge).rawget("store");
        if (!(store instanceof KahluaTable)) {
            return 0.0;
        }
        Object skills = ((KahluaTable) store).rawget("skills");
        if (!(skills instanceof KahluaTable)) {
            return 0.0;
        }
        return readLuaNumber((KahluaTable) skills, key);
    }

    public static PerkFactory.Perk perkOf(String key) {
        if (key == null) {
            return null;
        }
        PerkFactory.Perk perk = switch (key) {
            case "Fitness" -> PerkFactory.Perks.Fitness;
            case "Strength" -> PerkFactory.Perks.Strength;
            case "Axe" -> PerkFactory.Perks.Axe;
            case "Blunt" -> PerkFactory.Perks.Blunt;
            case "SmallBlunt" -> PerkFactory.Perks.SmallBlunt;
            case "LongBlade" -> PerkFactory.Perks.LongBlade;
            case "SmallBlade" -> PerkFactory.Perks.SmallBlade;
            case "Spear" -> PerkFactory.Perks.Spear;
            default -> null;
        };
        return perk == null ? null : PerkFactory.getPerk(perk);
    }

    public static int levelForXp(PerkFactory.Perk perk, double xp) {
        if (perk == null) {
            return 0;
        }
        int level = 0;
        for (int n = 1; n <= 10; n++) {
            float total = perk.getTotalXpForLevel(n);
            if (xp < total) {
                break;
            }
            level = n;
        }
        return level;
    }

    public static int skillLevel(String key) {
        return levelForXp(perkOf(key), skillXp(key));
    }

    public static String weaponSkillKey(IsoGameCharacter companion) {
        if (companion == null) {
            return null;
        }
        InventoryItem item = companion.getPrimaryHandItem();
        if (!(item instanceof HandWeapon hw)) {
            return null;
        }
        if (hw.isRanged() || "Throw".equals(hw.getSwingAnim())) {
            return null;
        }
        if (hw.isOfWeaponCategory(WeaponCategory.AXE)) {
            return "Axe";
        }
        if (hw.isOfWeaponCategory(WeaponCategory.BLUNT)) {
            return "Blunt";
        }
        if (hw.isOfWeaponCategory(WeaponCategory.SMALL_BLUNT)) {
            return "SmallBlunt";
        }
        if (hw.isOfWeaponCategory(WeaponCategory.LONG_BLADE)) {
            return "LongBlade";
        }
        if (hw.isOfWeaponCategory(WeaponCategory.SMALL_BLADE)) {
            return "SmallBlade";
        }
        if (hw.isOfWeaponCategory(WeaponCategory.SPEAR)) {
            return "Spear";
        }
        return null;
    }

    public static int rawWeaponSkill(IsoGameCharacter companion) {
        String key = weaponSkillKey(companion);
        return key == null ? 0 : skillLevel(key);
    }

    public static int weaponSkillEff(IsoGameCharacter companion) {
        String key = weaponSkillKey(companion);
        if (key == null) {
            return 0;
        }
        int raw = rawWeaponSkill(companion);
        return "Axe".equals(key) ? raw : Math.max(0, raw - 1);
    }

    public static int meleeCombatMod(IsoGameCharacter companion) {
        int level = weaponSkillEff(companion);
        if (level == 1) {
            return -2;
        }
        if (level == 2) {
            return 0;
        }
        if (level == 3) {
            return 1;
        }
        if (level == 4) {
            return 2;
        }
        if (level == 5) {
            return 3;
        }
        if (level == 6) {
            return 4;
        }
        if (level == 7) {
            return 5;
        }
        if (level == 8) {
            return 5;
        }
        if (level == 9) {
            return 6;
        }
        return level >= 10 ? 7 : -5;
    }

    public static double fatigue() {
        KahluaTable env = LuaManager.env;
        Object fight = env == null ? null : env.rawget("BridgeFight");
        double value = fight instanceof KahluaTable ? readLuaNumber((KahluaTable) fight, "fatigue") : 0.0;
        if (!(value >= 0.0)) {
            return 0.0;
        }
        return Math.min(1.0, value);
    }

    public static int exhaustionTier(double fatigue) {
        double stamina = 1.0 - fatigue;
        if (stamina > 0.75) {
            return 0;
        }
        if (stamina > 0.50) {
            return 1;
        }
        if (stamina > 0.25) {
            return 2;
        }
        if (stamina > 0.10) {
            return 3;
        }
        return 4;
    }

    private static int testDefendChance() {
        KahluaTable env = LuaManager.env;
        Object test = env == null ? null : env.rawget("SWMZombieTargetTest");
        if (!(test instanceof KahluaTable)) {
            return -1;
        }
        Object value = ((KahluaTable) test).rawget("defendChance");
        if (!(value instanceof Number)) {
            return -1;
        }
        double chance = ((Number) value).doubleValue();
        if (!(chance >= 0.0)) {
            return -1;
        }
        return chance >= 100.0 ? 100 : (int) chance;
    }

    private static KahluaTable testTable() {
        KahluaTable env = LuaManager.env;
        Object test = env == null ? null : env.rawget("SWMZombieTargetTest");
        return test instanceof KahluaTable ? (KahluaTable) test : null;
    }

    private static int testPartOverride() {
        KahluaTable test = testTable();
        if (test == null) {
            return -1;
        }
        Object value = test.rawget("partIndex");
        if (!(value instanceof Number)) {
            value = test.rawget("part");
        }
        if (value instanceof Number) {
            int index = (int) ((Number) value).doubleValue();
            return index >= 0 && index < BodyPartType.ToIndex(BodyPartType.MAX) ? index : -1;
        }
        if (value instanceof String) {
            BodyPartType type = BodyPartType.FromString(((String) value).trim());
            return type == BodyPartType.MAX ? -1 : BodyPartType.ToIndex(type);
        }
        return -1;
    }

    private static String testWoundKind() {
        KahluaTable test = testTable();
        if (test == null) {
            return null;
        }
        Object value = test.rawget("woundKind");
        if (!(value instanceof String)) {
            return null;
        }
        String kind = ((String) value).trim().toUpperCase();
        if ("SCRATCH".equals(kind) || "LACERATION".equals(kind) || "BITE".equals(kind) || "NONE".equals(kind)) {
            return kind;
        }
        return null;
    }

    private static int testBlocked() {
        KahluaTable test = testTable();
        if (test == null) {
            return -1;
        }
        Object value = test.rawget("blocked");
        if (value instanceof Boolean) {
            return (Boolean) value ? 1 : 0;
        }
        if (value instanceof Number) {
            return ((Number) value).doubleValue() != 0.0 ? 1 : 0;
        }
        return -1;
    }

    private static void applyTestOverrides(DamageRoll result) {
        int part = testPartOverride();
        if (part >= 0) {
            result.partIndex = part;
        }
        String kind = testWoundKind();
        if (kind != null) {
            result.woundKind = kind;
            if ("BITE".equals(kind)) {
                result.painType = 2;
            } else if ("SCRATCH".equals(kind) || "LACERATION".equals(kind)) {
                result.painType = 1;
            } else {
                result.painType = 0;
            }
        }
        int blocked = testBlocked();
        if (blocked >= 0) {
            result.blocked = blocked == 1;
        }
    }

    public static int defendChance(IsoZombie companion, int weaponEff, int fitness, int strength,
            int exhaustionTier, int surrounding) {
        int testChance = testDefendChance();
        if (testChance >= 0) {
            return testChance;
        }
        int chance = 15; // flat companion passive defense bonus
        if (companion != null && "KnifeDeath".equals(companion.getVariableString("ZombieHitReaction"))) {
            chance += 30;
        }
        chance += weaponEff * 3;
        chance += fitness * 2;
        chance += strength * 2;
        chance -= surrounding * 5;
        chance -= 2 * exhaustionTier;
        SandboxOptions sandbox = SandboxOptions.instance;
        if (sandbox != null && sandbox.lore != null && sandbox.lore.strength != null) {
            int loreStrength = sandbox.lore.strength.getValue();
            if (loreStrength == 1) {
                chance -= 7;
            } else if (loreStrength == 3) {
                chance += 7;
            }
        }
        return chance;
    }

    public static volatile int damageRollCount;
    public static volatile long lastDamageRollLog;

    public static final class DamageRoll {
        public String woundKind = "NONE";
        public boolean blocked;
        public boolean noHit;
        public int partIndex = -1;
        public float damage;
        public int painType;
        public String hitReaction = "Bite";
        public boolean wouldDragDown;
        public String wouldHitReaction = "Bite";
        public String dotSide = "";
        public int zombiesAttacking = 1;
        public int baseChance;
        public int baseBiteChance = 85;
        public int baseLacerationChance = 65;
        public int baseChanceBefore;
        public int baseBiteChanceBefore = 85;
        public int baseLacerationChanceBefore = 65;
        public boolean inactive;
        public int meleeCombatMod;
    }

    public static int rearVulnerability() {
        SandboxOptions sandbox = SandboxOptions.instance;
        if (sandbox == null || sandbox.rearVulnerability == null) {
            return 3;
        }
        return sandbox.rearVulnerability.getValue();
    }

    public static DamageRoll rollDamage(IsoZombie companion, IsoZombie attacker, String hitReaction) {
        DamageRoll result = new DamageRoll();
        if (companion == null || attacker == null) {
            result.noHit = true;
            return result;
        }
        String reaction = hitReaction;
        if (reaction == null || reaction.isEmpty()) {
            reaction = "Bite";
        }
        result.dotSide = companion.testDotSide(attacker);
        boolean isBehind = "BEHIND".equals(result.dotSide);
        boolean isLeftOrRight = "LEFT".equals(result.dotSide) || "RIGHT".equals(result.dotSide);
        if ("RIGHT".equals(result.dotSide)) {
            reaction = reaction + "LEFT";
        }
        if ("LEFT".equals(result.dotSide)) {
            reaction = reaction + "RIGHT";
        }
        result.hitReaction = reaction;
        result.meleeCombatMod = meleeCombatMod(companion);
        int baseChance = 15 + result.meleeCombatMod;
        int baseBiteChance = 85;
        int baseLacerationChance = 65;
        result.baseChanceBefore = baseChance;
        result.baseBiteChanceBefore = baseBiteChance;
        result.baseLacerationChanceBefore = baseLacerationChance;
        int zombiesAttacking = companion.getSurroundingAttackingZombies();
        zombiesAttacking = Math.max(zombiesAttacking, 1);
        result.zombiesAttacking = zombiesAttacking;
        baseChance -= (zombiesAttacking - 1) * 10;
        baseBiteChance -= (zombiesAttacking - 1) * 30;
        baseLacerationChance -= (zombiesAttacking - 1) * 15;
        int neededZedToDragDown = 3;
        SandboxOptions sandbox = SandboxOptions.instance;
        int loreStrength = sandbox != null && sandbox.lore != null && sandbox.lore.strength != null
                ? sandbox.lore.strength.getValue() : 2;
        if (loreStrength == 1) {
            neededZedToDragDown = 2;
        }
        if (loreStrength == 3) {
            neededZedToDragDown = 6;
        }
        if (companion.hasTrait(CharacterTrait.THICK_SKINNED)) {
            baseChance = (int)(baseChance * 1.3);
        }
        if (companion.hasTrait(CharacterTrait.THIN_SKINNED)) {
            baseChance = (int)(baseChance / 1.3);
        }
        boolean dragDownEnabled = sandbox != null && sandbox.lore != null
                && sandbox.lore.zombiesDragDown != null && sandbox.lore.zombiesDragDown.getValue();
        boolean crawlersDragDown = sandbox != null && sandbox.lore != null
                && sandbox.lore.zombiesCrawlersDragDown != null && sandbox.lore.zombiesCrawlersDragDown.getValue();
        int dragDownZeds = companion.getSurroundingAttackingZombies(crawlersDragDown);
        if (!"EndDeath".equals(companion.getHitReaction()) && !companion.isGodMod()
                && dragDownZeds >= neededZedToDragDown && dragDownEnabled && !companion.isSitOnGround()) {
            baseBiteChance = 0;
            baseLacerationChance = 0;
            baseChance = 0;
            result.wouldDragDown = true;
            result.wouldHitReaction = "EndDeath";
        } else {
            result.wouldHitReaction = reaction;
        }
        if (isBehind) {
            baseChance -= 15;
            baseBiteChance -= 25;
            baseLacerationChance -= 35;
            int rear = rearVulnerability();
            if (rear == 1) {
                baseChance += 15;
                baseBiteChance += 25;
                baseLacerationChance += 35;
            }
            if (rear == 2) {
                baseChance += 7;
                baseBiteChance += 17;
                baseLacerationChance += 23;
            }
            if (zombiesAttacking > 2) {
                baseBiteChance -= 15;
                baseLacerationChance -= 15;
            }
        }
        if (isLeftOrRight) {
            baseChance -= 30;
            baseBiteChance -= 7;
            baseLacerationChance -= 27;
            int rear = rearVulnerability();
            if (rear == 1) {
                baseChance += 30;
                baseBiteChance += 7;
                baseLacerationChance += 27;
            }
            if (rear == 2) {
                baseChance += 15;
                baseBiteChance += 4;
                baseLacerationChance += 15;
            }
        }
        int partIndex = -1;
        if (!attacker.crawling) {
            if (Rand.Next(10) == 0) {
                partIndex = Rand.Next(BodyPartType.ToIndex(BodyPartType.Hand_L),
                        BodyPartType.ToIndex(BodyPartType.Groin) + 1);
            } else {
                partIndex = Rand.Next(BodyPartType.ToIndex(BodyPartType.Hand_L),
                        BodyPartType.ToIndex(BodyPartType.Neck) + 1);
            }
            float chanceToGetNeck = 10.0F * zombiesAttacking;
            if (isBehind) {
                chanceToGetNeck += 5.0F;
            }
            if (isLeftOrRight) {
                chanceToGetNeck += 2.0F;
            }
            if (isBehind && Rand.Next(100) < chanceToGetNeck) {
                partIndex = BodyPartType.ToIndex(BodyPartType.Neck);
            }
            if (partIndex == BodyPartType.ToIndex(BodyPartType.Head)
                    || partIndex == BodyPartType.ToIndex(BodyPartType.Neck)) {
                int percent = 70;
                if (isBehind) {
                    percent = 90;
                }
                if (isLeftOrRight) {
                    percent = 80;
                }
                if (Rand.Next(100) > percent) {
                    boolean done = false;
                    while (!done) {
                        done = true;
                        partIndex = Rand.Next(BodyPartType.ToIndex(BodyPartType.Torso_Lower) + 1);
                        if (partIndex == BodyPartType.ToIndex(BodyPartType.Head)
                                || partIndex == BodyPartType.ToIndex(BodyPartType.Neck)
                                || partIndex == BodyPartType.ToIndex(BodyPartType.Groin)) {
                            done = false;
                        }
                    }
                }
            }
        } else {
            if (Rand.Next(2) != 0) {
                result.noHit = true;
                result.woundKind = "NONE";
                result.partIndex = -1;
                applyTestOverrides(result);
                return result;
            }
            if (Rand.Next(10) == 0) {
                partIndex = Rand.Next(BodyPartType.ToIndex(BodyPartType.Groin),
                        BodyPartType.ToIndex(BodyPartType.MAX));
            } else {
                partIndex = Rand.Next(BodyPartType.ToIndex(BodyPartType.UpperLeg_L),
                        BodyPartType.ToIndex(BodyPartType.MAX));
            }
        }
        result.partIndex = partIndex;
        boolean inactive = attacker.inactive;
        result.inactive = inactive;
        if (inactive) {
            baseChance += 20;
            baseBiteChance += 20;
            baseLacerationChance += 20;
        }
        result.baseChance = baseChance;
        result.baseBiteChance = baseBiteChance;
        result.baseLacerationChance = baseLacerationChance;
        float damage = Rand.Next(1000) / 1000.0F;
        damage *= Rand.Next(10) + 10;
        result.damage = damage;
        if (Rand.Next(100) > baseChance) {
            boolean scratch = true;
            boolean laceration = false;
            boolean bitten = false;
            if (Rand.Next(100) > baseLacerationChance) {
                scratch = false;
                laceration = true;
            }
            if (Rand.Next(100) > baseBiteChance) {
                scratch = false;
                laceration = false;
                bitten = true;
            }
            if (scratch) {
                float defense = companion.getBodyPartClothingDefense(partIndex, false, false);
                result.woundKind = "SCRATCH";
                result.painType = Rand.Next(100) < defense ? 0 : 1;
                result.blocked = result.painType == 0;
            } else if (laceration) {
                float defense = companion.getBodyPartClothingDefense(partIndex, false, false);
                result.woundKind = "LACERATION";
                result.painType = Rand.Next(100) < defense ? 0 : 1;
                result.blocked = result.painType == 0;
            } else {
                float defense = companion.getBodyPartClothingDefense(partIndex, true, false);
                result.woundKind = "BITE";
                result.painType = Rand.Next(100) < defense ? 0 : 2;
                result.blocked = result.painType == 0;
            }
        } else {
            result.woundKind = "NONE";
            result.painType = 0;
        }
        applyTestOverrides(result);
        return result;
    }

    public static void logDamageRoll(DamageRoll roll) {
        if (roll == null) {
            return;
        }
        damageRollCount++;
        long now = System.currentTimeMillis();
        if (damageRollCount > 5 && now - lastDamageRollLog < 5000L) {
            return;
        }
        lastDamageRollLog = now;
        System.out.println(PREFIX + "damage roll: kind=" + roll.woundKind + " part=" + roll.partIndex
                + " damage=" + roll.damage + " blocked=" + roll.blocked + " noHit=" + roll.noHit
                + " hitReaction=" + roll.hitReaction + " dotSide=" + roll.dotSide
                + " attacking=" + roll.zombiesAttacking
                + " base=" + roll.baseChance + "/" + roll.baseBiteChance + "/" + roll.baseLacerationChance
                + " meleeMod=" + roll.meleeCombatMod + " inactive=" + roll.inactive
                + " dragDown=" + roll.wouldDragDown + " wouldReaction=" + roll.wouldHitReaction
                + " cantBite=skipped (rolls=" + damageRollCount + ")");
    }
}
