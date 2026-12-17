package swmzombietarget;

import se.krka.kahlua.vm.KahluaTable;
import zombie.Lua.LuaManager;
import zombie.characters.IsoZombie;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.pathfind.PathFindBehavior2;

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
}
