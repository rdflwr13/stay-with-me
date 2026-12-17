package zombie;

public class SandboxOptions {
    public static final SandboxOptions instance = new SandboxOptions();

    public final ZombieLore lore = new ZombieLore();

    public static class ZombieLore {
        public final EnumSandboxOption strength = new EnumSandboxOption();
    }

    public static class EnumSandboxOption {
        public int getValue() {
            return 2;
        }
    }
}
