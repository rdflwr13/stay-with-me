package zombie.characters;

import zombie.iso.IsoMovingObject;
import zombie.iso.Vector2;

public class IsoGameCharacter extends IsoMovingObject {
    private boolean updateModelTextures;

    public void checkUpdateModelTextures() {
    }

    public boolean isDead() {
        return false;
    }

    public Stats getStats() {
        return null;
    }

    public Vector2 getLookVector(Vector2 v) {
        return v;
    }

    public static class TorchInfo {
        public int id;
        public float x;
        public float y;
        public float z;
        public float r;
        public float g;
        public float b;
        public float angleX;
        public float angleY;
        public float dist;
        public float strength;
        public boolean cone;
        public float dot;
        public int focusing;

        public static TorchInfo alloc() {
            return new TorchInfo();
        }

        public static void release(TorchInfo info) {
        }
    }
}
