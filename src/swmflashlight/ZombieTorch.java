package swmflashlight;

import java.util.ArrayList;
import java.util.HashMap;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoGameCharacter.TorchInfo;
import zombie.inventory.InventoryItem;
import zombie.iso.LightingJNI;
import zombie.iso.Vector2;

@Exposer.LuaClass(name = "ZombieTorch")
public final class ZombieTorch {
    private static final String PREFIX = "[SWM Flashlight] ";
    private static final int ID_BASE = 3500;
    private static final int ID_COUNT = 8;
    private static final Object LOCK = new Object();
    private static final HashMap<String, Entry> torches = new HashMap<>();
    private static final Vector2 LOOK = new Vector2();
    private static final TorchInfo[] COPIES = new TorchInfo[ID_COUNT];
    private static boolean disabled;
    private static int nextSlot;

    static {
        for (int i = 0; i < ID_COUNT; i++) {
            COPIES[i] = new TorchInfo();
        }
    }

    private static final class Entry {
        final TorchInfo info;
        boolean active;

        Entry(TorchInfo info) {
            this.info = info;
        }
    }

    private ZombieTorch() {
    }

    @LuaMethod
    public static boolean available() {
        return !disabled && LightingJNI.init;
    }

    @LuaMethod
    public static boolean set(String key, IsoGameCharacter body, InventoryItem item) {
        if (disabled || !LightingJNI.init || key == null || body == null || item == null) {
            return false;
        }
        try {
            synchronized (LOCK) {
                Entry entry = torches.get(key);
                if (entry == null) {
                    int slot = allocSlot();
                    if (slot < 0) {
                        return false;
                    }
                    TorchInfo info = TorchInfo.alloc();
                    info.id = ID_BASE + slot;
                    entry = new Entry(info);
                    torches.put(key, entry);
                }
                TorchInfo info = entry.info;
                entry.active = true;
                info.x = body.getX();
                info.y = body.getY();
                info.z = body.getZ();
                info.r = 1.0f;
                info.g = 0.8235294f;
                info.b = 0.7058824f;
                body.getLookVector(LOOK);
                info.angleX = LOOK.x;
                info.angleY = LOOK.y;
                info.dist = item.getLightDistance();
                info.strength = item.getLightStrength();
                info.cone = item.isTorchCone();
                info.dot = item.getTorchDot();
                info.focusing = 0;
                LightingJNI.updateTorch(
                    info.id, info.x, info.y, info.z + 32.0f,
                    info.r, info.g, info.b, info.angleX, info.angleY,
                    info.dist, info.strength, info.cone, info.dot, info.focusing);
                return true;
            }
        } catch (Throwable t) {
            disable(t);
            return false;
        }
    }

    @LuaMethod
    public static void setActive(String key, boolean on) {
        if (disabled || !LightingJNI.init || key == null) {
            return;
        }
        try {
            synchronized (LOCK) {
                Entry entry = torches.get(key);
                if (entry == null) {
                    return;
                }
                TorchInfo info = entry.info;
                if (on) {
                    entry.active = true;
                    LightingJNI.updateTorch(
                        info.id, info.x, info.y, info.z + 32.0f,
                        info.r, info.g, info.b, info.angleX, info.angleY,
                        info.dist, info.strength, info.cone, info.dot, info.focusing);
                } else {
                    entry.active = false;
                    LightingJNI.removeTorch(info.id);
                }
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    @LuaMethod
    public static void clear(String key) {
        if (disabled || key == null) {
            return;
        }
        try {
            synchronized (LOCK) {
                Entry entry = torches.remove(key);
                if (entry == null) {
                    return;
                }
                if (LightingJNI.init) {
                    LightingJNI.removeTorch(entry.info.id);
                }
                TorchInfo.release(entry.info);
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    @LuaMethod
    public static void clearAll() {
        if (disabled) {
            return;
        }
        try {
            synchronized (LOCK) {
                for (Entry entry : torches.values()) {
                    if (LightingJNI.init) {
                        LightingJNI.removeTorch(entry.info.id);
                    }
                    TorchInfo.release(entry.info);
                }
                torches.clear();
                nextSlot = 0;
            }
        } catch (Throwable t) {
            disable(t);
        }
    }

    @LuaMethod
    public static boolean active(String key) {
        synchronized (LOCK) {
            Entry entry = key == null ? null : torches.get(key);
            return entry != null && entry.active;
        }
    }

    public static void appendTo(ArrayList<TorchInfo> out) {
        if (disabled || out == null) {
            return;
        }
        synchronized (LOCK) {
            int n = 0;
            for (Entry entry : torches.values()) {
                if (!entry.active || n >= COPIES.length) {
                    continue;
                }
                TorchInfo src = entry.info;
                TorchInfo copy = COPIES[n++];
                copy.id = src.id;
                copy.x = src.x;
                copy.y = src.y;
                copy.z = src.z;
                copy.r = src.r;
                copy.g = src.g;
                copy.b = src.b;
                copy.angleX = src.angleX;
                copy.angleY = src.angleY;
                copy.dist = src.dist;
                copy.strength = src.strength;
                copy.cone = src.cone;
                copy.dot = src.dot;
                copy.focusing = src.focusing;
                out.add(copy);
            }
        }
    }

    private static int allocSlot() {
        for (int i = 0; i < ID_COUNT; i++) {
            int slot = (nextSlot + i) % ID_COUNT;
            if (!slotUsed(slot)) {
                nextSlot = (slot + 1) % ID_COUNT;
                return slot;
            }
        }
        return -1;
    }

    private static boolean slotUsed(int slot) {
        int id = ID_BASE + slot;
        for (Entry entry : torches.values()) {
            if (entry.info.id == id) {
                return true;
            }
        }
        return false;
    }

    private static void disable(Throwable t) {
        if (disabled) {
            return;
        }
        disabled = true;
        System.out.println(PREFIX + "disabled: " + t);
    }
}
