package zombie.network;

import zombie.core.network.ByteBufferWriter;

public class PacketTypes {
    public enum PacketType {
        ZombieHitPlayer;

        public void doPacket(ByteBufferWriter bb) {
        }

        public void send(IConnection connection) {
        }
    }
}
