package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.raknet.UdpConnection;
import zombie.network.anticheats.Result;
import zombie.network.packets.INetworkPacket;
import zombie.network.packets.hit.ZombieHitPlayerPacket;

@Patch(className = "zombie.network.anticheats.AntiCheatTarget", methodName = "validate", isAdvice = true)
public final class Patch_AntiCheatTarget {
    public static volatile boolean bound;

    private Patch_AntiCheatTarget() {
    }

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) UdpConnection connection, @Patch.Argument(1) INetworkPacket packet,
            @Patch.Return(readOnly = false) Result ret) {
        if (packet instanceof ZombieHitPlayerPacket hit && hit.target != null && hit.target.getPlayer() == null) {
            ret = Result.ACCEPT;
            if (!bound) {
                bound = true;
                System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.anticheats.AntiCheatTarget.validate (companion target)");
            }
        }
    }
}
