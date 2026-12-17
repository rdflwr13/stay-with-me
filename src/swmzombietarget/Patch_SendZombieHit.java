package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.network.ByteBufferWriter;
import zombie.network.GameClient;
import zombie.network.PacketTypes;
import zombie.network.packets.hit.ZombieHitPlayerPacket;

@Patch(className = "zombie.network.GameClient", methodName = "sendZombieHit", isAdvice = true)
public final class Patch_SendZombieHit {
    public static volatile boolean bound;

    private Patch_SendZombieHit() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.Argument(0) IsoZombie wielder, @Patch.Argument(1) IsoPlayer target,
            @Patch.Argument(2) boolean didDamage, @Patch.Argument(3) String hitReaction, @Patch.Argument(4) int bodyPart) {
        if (target != null) {
            return false;
        }
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null) {
            return false;
        }
        if (wielder == null || wielder.isRemoteZombie() || GameClient.connection == null) {
            return true;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.network.GameClient.sendZombieHit (companion target)");
        }
        ByteBufferWriter bbw = GameClient.connection.startPacket();
        try {
            PacketTypes.PacketType.ZombieHitPlayer.doPacket(bbw);
            ZombieHitPlayerPacket packet = new ZombieHitPlayerPacket();
            packet.set(wielder, null, didDamage, hitReaction, bodyPart);
            packet.write(bbw);
            PacketTypes.PacketType.ZombieHitPlayer.send(GameClient.connection);
        } catch (Exception e) {
            GameClient.connection.cancelPacket();
        }
        return true;
    }
}
