package swmsleepfix;

import java.util.ArrayList;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.KahluaTable;
import se.krka.kahlua.vm.LuaCallFrame;
import zombie.Lua.LuaManager;
import zombie.characters.IsoZombie;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoMovingObject;

@Exposer.LuaClass(name = "SwmScanTest")
public final class SwmScanTest {
    private static final String PREFIX = "[SWM Scan Test] ";

    private static volatile boolean disabled;
    private static boolean loggedInstall;
    private static boolean loggedZombieFilter;
    private static boolean loggedMoverFilter;

    private static KahluaTable hookedEnv;
    private static KahluaTable zombieIndex;
    private static KahluaTable squareIndex;
    private static Object originalZombieEntry;
    private static Object originalMoverEntry;
    private static JavaFunction zombieFunction;
    private static JavaFunction moverFunction;

    private SwmScanTest() {
    }

    public static IsoZombie resolveCompanion() {
        if (disabled) {
            return null;
        }
        try {
            KahluaTable env = LuaManager.env;
            Object bridge = env == null ? null : env.rawget("Bridge");
            Object body = bridge instanceof KahluaTable ? ((KahluaTable) bridge).rawget("body") : null;
            if (body instanceof IsoZombie) {
                IsoZombie zombie = (IsoZombie) body;
                if (!zombie.isDead()) {
                    return zombie;
                }
            }
            return null;
        } catch (Throwable t) {
            disable(t);
            return null;
        }
    }

    public static ArrayList<IsoZombie> filterZombieList(IsoCell cell) {
        if (cell == null) {
            return null;
        }
        ArrayList<IsoZombie> raw = cell.getZombieList();
        if (disabled || raw == null) {
            return raw;
        }
        IsoZombie companion = resolveCompanion();
        if (companion == null || !containsIdentity(raw, companion)) {
            return raw;
        }
        ArrayList<IsoZombie> out = new ArrayList<>(raw.size());
        for (int i = 0; i < raw.size(); i++) {
            IsoZombie z = raw.get(i);
            if (z != companion) {
                out.add(z);
            }
        }
        if (!loggedZombieFilter) {
            loggedZombieFilter = true;
            System.out.println(PREFIX + "filtered companion from Lua getZombieList (raw=" + raw.size()
                    + " filtered=" + out.size() + ")");
        }
        return out;
    }

    public static ArrayList<IsoMovingObject> filterMovingObjects(IsoGridSquare square) {
        if (square == null) {
            return null;
        }
        ArrayList<IsoMovingObject> raw = square.getMovingObjects();
        if (disabled || raw == null) {
            return raw;
        }
        IsoZombie companion = resolveCompanion();
        if (companion == null || !containsIdentity(raw, companion)) {
            return raw;
        }
        ArrayList<IsoMovingObject> out = new ArrayList<>(raw.size());
        for (int i = 0; i < raw.size(); i++) {
            IsoMovingObject o = raw.get(i);
            if (o != companion) {
                out.add(o);
            }
        }
        if (!loggedMoverFilter) {
            loggedMoverFilter = true;
            System.out.println(PREFIX + "filtered companion from Lua getMovingObjects (raw=" + raw.size()
                    + " filtered=" + out.size() + ")");
        }
        return out;
    }

    @LuaMethod
    public static boolean install() {
        if (disabled) {
            return false;
        }
        try {
            KahluaTable env = LuaManager.env;
            if (env == null) {
                return false;
            }
            if (env != hookedEnv) {
                resetState();
                hookedEnv = env;
                loggedInstall = false;
            }
            Object classMetatablesObj = env.rawget("__classmetatables");
            if (!(classMetatablesObj instanceof KahluaTable)) {
                return false;
            }
            KahluaTable classMetatables = (KahluaTable) classMetatablesObj;
            Object zombieMetaObj = classMetatables.rawget(IsoCell.class);
            Object squareMetaObj = classMetatables.rawget(IsoGridSquare.class);
            if (!(zombieMetaObj instanceof KahluaTable) || !(squareMetaObj instanceof KahluaTable)) {
                return false;
            }
            Object zombieIndexObj = ((KahluaTable) zombieMetaObj).rawget("__index");
            Object squareIndexObj = ((KahluaTable) squareMetaObj).rawget("__index");
            if (!(zombieIndexObj instanceof KahluaTable) || !(squareIndexObj instanceof KahluaTable)) {
                return false;
            }
            KahluaTable zIndex = (KahluaTable) zombieIndexObj;
            KahluaTable sIndex = (KahluaTable) squareIndexObj;

            if (zombieIndex != zIndex) {
                zombieIndex = zIndex;
                originalZombieEntry = zIndex.rawget("getZombieList");
                zombieFunction = newZombieFunction();
            }
            zIndex.rawset("getZombieList", zombieFunction);

            if (squareIndex != sIndex) {
                squareIndex = sIndex;
                originalMoverEntry = sIndex.rawget("getMovingObjects");
                moverFunction = newMoverFunction();
            }
            sIndex.rawset("getMovingObjects", moverFunction);

            if (!loggedInstall) {
                loggedInstall = true;
                System.out.println(PREFIX + "installed Lua scan filter getZombieList/getMovingObjects");
            }
            return true;
        } catch (Throwable t) {
            disable(t);
            return false;
        }
    }

    @LuaMethod
    public static boolean installed() {
        if (disabled) {
            return false;
        }
        try {
            KahluaTable env = LuaManager.env;
            if (env == null || env != hookedEnv) {
                return false;
            }
            return zombieIndex != null && zombieFunction != null
                    && zombieIndex.rawget("getZombieList") == zombieFunction
                    && squareIndex != null && moverFunction != null
                    && squareIndex.rawget("getMovingObjects") == moverFunction;
        } catch (Throwable t) {
            disable(t);
            return false;
        }
    }

    @LuaMethod
    public static void uninstall() {
        try {
            if (zombieIndex != null && zombieFunction != null
                    && zombieIndex.rawget("getZombieList") == zombieFunction) {
                zombieIndex.rawset("getZombieList", originalZombieEntry);
            }
            if (squareIndex != null && moverFunction != null
                    && squareIndex.rawget("getMovingObjects") == moverFunction) {
                squareIndex.rawset("getMovingObjects", originalMoverEntry);
            }
        } catch (Throwable t) {
            disable(t);
        }
        resetState();
    }

    @LuaMethod
    public static ArrayList<IsoZombie> rawZombieList(IsoCell cell) {
        return cell == null ? null : cell.getZombieList();
    }

    @LuaMethod
    public static ArrayList<IsoMovingObject> rawMovingObjects(IsoGridSquare square) {
        return square == null ? null : square.getMovingObjects();
    }

    @LuaMethod
    public static String status() {
        return "installed=" + installed() + " disabled=" + disabled;
    }

    private static JavaFunction newZombieFunction() {
        return new JavaFunction() {
            @Override
            public int call(LuaCallFrame callFrame, int nArguments) {
                Object self = nArguments > 0 ? callFrame.get(0) : null;
                ArrayList<IsoZombie> result = null;
                if (self instanceof IsoCell) {
                    IsoCell cell = (IsoCell) self;
                    try {
                        result = filterZombieList(cell);
                    } catch (Throwable t) {
                        disable(t);
                        result = cell.getZombieList();
                    }
                }
                callFrame.push(result);
                return 1;
            }
        };
    }

    private static JavaFunction newMoverFunction() {
        return new JavaFunction() {
            @Override
            public int call(LuaCallFrame callFrame, int nArguments) {
                Object self = nArguments > 0 ? callFrame.get(0) : null;
                ArrayList<IsoMovingObject> result = null;
                if (self instanceof IsoGridSquare) {
                    IsoGridSquare square = (IsoGridSquare) self;
                    try {
                        result = filterMovingObjects(square);
                    } catch (Throwable t) {
                        disable(t);
                        result = square.getMovingObjects();
                    }
                }
                callFrame.push(result);
                return 1;
            }
        };
    }

    private static boolean containsIdentity(ArrayList<?> list, Object target) {
        for (int i = 0; i < list.size(); i++) {
            if (list.get(i) == target) {
                return true;
            }
        }
        return false;
    }

    private static void resetState() {
        zombieIndex = null;
        squareIndex = null;
        originalZombieEntry = null;
        originalMoverEntry = null;
        zombieFunction = null;
        moverFunction = null;
    }

    private static void disable(Throwable t) {
        if (disabled) {
            return;
        }
        disabled = true;
        System.out.println(PREFIX + "disabled: " + t);
    }
}
