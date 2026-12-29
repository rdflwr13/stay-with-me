package zombie.iso;

import java.util.ArrayList;

import zombie.iso.areas.IsoRoom;

public class IsoGridSquare {
    public ArrayList<IsoMovingObject> getMovingObjects() {
        return null;
    }

    public int getX() {
        return 0;
    }

    public int getY() {
        return 0;
    }

    public int getZ() {
        return 0;
    }

    public IsoRoom getRoom() {
        return null;
    }

    public boolean isSomethingTo(IsoGridSquare other) {
        return false;
    }
}
