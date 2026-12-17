package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.network.packets.hit.ZombieHitPlayerPacket;

@Patch(className = "zombie.network.packets.hit.ZombieHitPlayerPacket", methodName = "getPlayerId", isAdvice = true)
public final class Patch_HitPacketPlayerId {
    public static volatile boolean bound;

    private Patch_HitPacketPlayerId() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This ZombieHitPlayerPacket self) {
        if (self == null || self.target == null || self.target.getPlayer() != null) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.packets.hit.ZombieHitPlayerPacket.getPlayerId (companion target)");
        }
        return true;
    }
}
