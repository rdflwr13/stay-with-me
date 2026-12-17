package zombie.network;

import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.raknet.UdpConnection;

public class GameClient {
    public static boolean client;
    public static UdpConnection connection;

    public static void sendZombieHit(IsoZombie wielder, IsoPlayer target, boolean didDamage, String hitReaction, int bodyPart) {
    }
}
