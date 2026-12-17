package zombie.core.raknet;

import zombie.core.network.ByteBufferWriter;
import zombie.network.IConnection;

public class UdpConnection implements IConnection {
    public ByteBufferWriter startPacket() {
        return new ByteBufferWriter();
    }

    public void cancelPacket() {
    }
}
