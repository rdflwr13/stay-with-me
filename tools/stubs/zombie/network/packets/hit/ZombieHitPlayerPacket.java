package zombie.network.packets.hit;

import zombie.characters.IsoPlayer;
import zombie.characters.IsoZombie;
import zombie.core.network.ByteBufferWriter;
import zombie.network.fields.hit.Player;
import zombie.network.fields.hit.Zombie;

public class ZombieHitPlayerPacket extends Zombie {
    public final Player target = new Player();

    public void set(IsoZombie wielder, IsoPlayer target, boolean didDamage, String hitReaction, int bodyPart) {
    }

    public void write(ByteBufferWriter b) {
    }

    public short getPlayerId() {
        return 0;
    }
}
