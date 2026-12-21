package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.raknet.UdpConnection;
import zombie.network.packets.hit.ZombieHitPlayerPacket;

@Patch(className = "zombie.network.packets.hit.ZombieHitPlayerPacket", methodName = "log", isAdvice = true)
public final class Patch_HitPacketLog {
    public static volatile boolean bound;

    private Patch_HitPacketLog() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This ZombieHitPlayerPacket self, @Patch.Argument(0) UdpConnection connection) {
        if (self == null || self.target == null || self.target.getPlayer() != null) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.packets.hit.ZombieHitPlayerPacket.log (companion target)");
        }
        return true;
    }
}
