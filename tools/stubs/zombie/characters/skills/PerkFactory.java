package zombie.characters.skills;

public final class PerkFactory {
    private PerkFactory() {
    }

    public static class Perk {
        public float getTotalXpForLevel(int level) {
            return 0f;
        }
    }

    public static final class Perks {
        private Perks() {
        }

        public static final Perk Fitness = new Perk();
        public static final Perk Strength = new Perk();
        public static final Perk Axe = new Perk();
        public static final Perk Blunt = new Perk();
        public static final Perk SmallBlunt = new Perk();
        public static final Perk LongBlade = new Perk();
        public static final Perk SmallBlade = new Perk();
        public static final Perk Spear = new Perk();
    }

    public static Perk getPerk(Perk perk) {
        return perk;
    }
}
