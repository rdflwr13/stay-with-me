package swmzombietarget;

import se.krka.kahlua.vm.KahluaTable;
import zombie.SandboxOptions;
import zombie.Lua.LuaManager;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.characters.skills.PerkFactory;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.pathfind.PathFindBehavior2;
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

    public static int weaponSkillEff(IsoGameCharacter companion) {
        if (companion == null) {
            return 0;
        }
        InventoryItem item = companion.getPrimaryHandItem();
        if (!(item instanceof HandWeapon hw)) {
            return 0;
        }
        if (hw.isRanged() || "Throw".equals(hw.getSwingAnim())) {
            return 0;
        }
        String key = null;
        if (hw.isOfWeaponCategory(WeaponCategory.AXE)) {
            key = "Axe";
        } else if (hw.isOfWeaponCategory(WeaponCategory.BLUNT)) {
            key = "Blunt";
        } else if (hw.isOfWeaponCategory(WeaponCategory.SMALL_BLUNT)) {
            key = "SmallBlunt";
        } else if (hw.isOfWeaponCategory(WeaponCategory.LONG_BLADE)) {
            key = "LongBlade";
        } else if (hw.isOfWeaponCategory(WeaponCategory.SMALL_BLADE)) {
            key = "SmallBlade";
        } else if (hw.isOfWeaponCategory(WeaponCategory.SPEAR)) {
            key = "Spear";
        }
        if (key == null) {
            return 0;
        }
        int raw = skillLevel(key);
        return "Axe".equals(key) ? raw : Math.max(0, raw - 1);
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

    public static int defendChance(IsoZombie companion, int weaponEff, int fitness, int strength,
            int exhaustionTier, int surrounding) {
        int chance = 0;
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
}
