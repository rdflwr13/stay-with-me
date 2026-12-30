package zombie;

public class SandboxOptions {
    public static final SandboxOptions instance = new SandboxOptions();

    public final ZombieLore lore = new ZombieLore();
    public final EnumSandboxOption rearVulnerability = new EnumSandboxOption();

    public static class ZombieLore {
        public final EnumSandboxOption strength = new EnumSandboxOption();
        public final EnumSandboxOption mortality = new EnumSandboxOption();
        public final BooleanSandboxOption zombiesDragDown = new BooleanSandboxOption();
        public final BooleanSandboxOption zombiesCrawlersDragDown = new BooleanSandboxOption();
    }

    public static class EnumSandboxOption {
        public int getValue() {
            return 2;
        }
    }

    public static class BooleanSandboxOption {
        public boolean getValue() {
            return false;
        }
    }
}
