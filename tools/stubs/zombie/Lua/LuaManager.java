package zombie.Lua;

import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.vm.KahluaTable;

public class LuaManager {
    public static KahluaTable env;
    public static J2SEPlatform platform;

    public static String getLuaCacheDir() {
        return null;
    }

    public static void call(String func, Object param1) {
    }
}
