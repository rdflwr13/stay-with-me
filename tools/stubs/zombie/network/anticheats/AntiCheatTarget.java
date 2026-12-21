package zombie.network.anticheats;

import zombie.core.raknet.UdpConnection;
import zombie.network.packets.INetworkPacket;

public class AntiCheatTarget {
    public Result validate(UdpConnection connection, INetworkPacket packet) {
        return Result.ACCEPT;
    }
}
