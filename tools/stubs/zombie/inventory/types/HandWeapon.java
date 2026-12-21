package zombie.inventory.types;

import zombie.inventory.InventoryItem;
import zombie.scripting.objects.WeaponCategory;

public class HandWeapon extends InventoryItem {
    public boolean isRanged() {
        return false;
    }

    public boolean isOfWeaponCategory(WeaponCategory weaponCategory) {
        return false;
    }
}
