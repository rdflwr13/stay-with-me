package zombie.iso;

public class IsoMovingObject {
    public float getX() {
        return 0f;
    }

    public float getY() {
        return 0f;
    }

    public float getZ() {
        return 0f;
    }

    public IsoGridSquare getCurrentSquare() {
        return null;
    }

    public IsoGridSquare getSquare() {
        return null;
    }

    public float DistTo(IsoMovingObject other) {
        return 0f;
    }

    public IsoCell getCell() {
        return null;
    }

    public boolean isOnFloor() {
        return false;
    }

    public void setOnFloor(boolean onFloor) {
    }

    public void setCloseKilled(boolean closeKilled) {
    }

    public void setHitForce(float hitForce) {
    }
}
