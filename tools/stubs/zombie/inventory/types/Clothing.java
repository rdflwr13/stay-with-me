package zombie.inventory.types;

import zombie.characterTextures.BloodBodyPartType;
import zombie.core.skinnedmodel.visual.ItemVisual;
import zombie.inventory.InventoryItem;

public class Clothing extends InventoryItem {
    public float getDefForPart(BloodBodyPartType part, boolean bite, boolean bullet) {
        return 0.0F;
    }

    public ItemVisual getVisual() {
        return null;
    }
}
