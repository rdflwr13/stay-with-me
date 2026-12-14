package swmllm.support;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.Lua.LuaManager;

@Exposer.LuaClass(name = "SWMSharedFile")
public final class SWMSharedFile {
    private SWMSharedFile() {
    }

    private static File file(String name) {
        return new File(LuaManager.getLuaCacheDir(), name.replace('\\', '/'));
    }

    @LuaMethod
    public static BufferedReader reader(String name) {
        File file = file(name);
        if (!file.exists()) {
            return null;
        }
        try {
            return new BufferedReader(new InputStreamReader(new FileInputStream(file), StandardCharsets.UTF_8));
        } catch (IOException e) {
            return null;
        }
    }

    @LuaMethod
    public static BufferedWriter writer(String name) {
        return open(name, false);
    }

    @LuaMethod
    public static BufferedWriter appender(String name) {
        return open(name, true);
    }

    @LuaMethod
    public static boolean exists(String name) {
        return file(name).exists();
    }

    private static BufferedWriter open(String name, boolean append) {
        File file = file(name);
        File parent = file.getParentFile();
        if (parent != null) {
            parent.mkdirs();
        }
        try {
            return new BufferedWriter(new OutputStreamWriter(new FileOutputStream(file, append), StandardCharsets.UTF_8));
        } catch (IOException e) {
            return null;
        }
    }
}
