package swmperfdev;

import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.LuaClosure;

@Exposer.LuaClass(name = "SwmPerfProf")
public final class SwmPerfProf {
    private static final String PREFIX = "[SWM Perf] ";
    private static final Object LOCK = new Object();
    private static final int DEFAULT_INTERVAL_MS = 3000;
    private static final int DEFAULT_TOP = 15;
    private static final String DEFAULT_FILTER = "Bridge";

    private static final ThreadLocal<FrameStack> STACKS = ThreadLocal.withInitial(FrameStack::new);
    private static final ConcurrentHashMap<Object, String> LUA_FILES = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<Object, String> LUA_LABELS = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<Object, String> JAVA_LABELS = new ConcurrentHashMap<>();
    private static final HashMap<String, Stat> STATS = new HashMap<>();

    private static final Field INVOKER_CLAZZ;
    private static final Field INVOKER_NAME;

    private static volatile boolean active;
    private static volatile long ownerThreadId = -1L;
    private static volatile int intervalMs = DEFAULT_INTERVAL_MS;
    private static volatile int topN = DEFAULT_TOP;
    private static volatile String filter = DEFAULT_FILTER;
    private static volatile Thread printer;
    private static volatile long windowFrames;
    private static long windowStartNanos;

    static {
        Field clazzField = null;
        Field nameField = null;
        try {
            Class<?> invoker = Class.forName("se.krka.kahlua.integration.expose.LuaJavaInvoker");
            clazzField = invoker.getDeclaredField("clazz");
            clazzField.setAccessible(true);
            nameField = invoker.getDeclaredField("name");
            nameField.setAccessible(true);
        } catch (Throwable ignored) {
            clazzField = null;
            nameField = null;
        }
        INVOKER_CLAZZ = clazzField;
        INVOKER_NAME = nameField;
    }

    private SwmPerfProf() {
    }

    @LuaMethod
    public static String start() {
        return startWith(DEFAULT_INTERVAL_MS, DEFAULT_TOP, DEFAULT_FILTER);
    }

    @LuaMethod
    public static String startWith(double interval, double top, String filterText) {
        int useInterval = interval > 0.0 ? (int) interval : DEFAULT_INTERVAL_MS;
        int useTop = top > 0.0 ? (int) top : DEFAULT_TOP;
        String useFilter = filterText == null ? DEFAULT_FILTER : filterText;
        Thread old;
        synchronized (LOCK) {
            intervalMs = useInterval;
            topN = useTop;
            filter = useFilter;
            STATS.clear();
            LUA_FILES.clear();
            LUA_LABELS.clear();
            JAVA_LABELS.clear();
            STACKS.get().clear();
            windowStartNanos = System.nanoTime();
            windowFrames = 0L;
            ownerThreadId = Thread.currentThread().getId();
            active = true;
            old = printer;
            if (old != null) {
                old.interrupt();
            }
            Thread thread = new Thread(SwmPerfProf::printerLoop, "SWM-Perf-Profiler");
            thread.setDaemon(true);
            printer = thread;
            thread.start();
        }
        System.out.println(PREFIX + "started interval=" + intervalMs + "ms top=" + topN + " filter=" + filter);
        return status();
    }

    @LuaMethod
    public static String stop() {
        Thread thread;
        synchronized (LOCK) {
            if (!active) {
                return "not active";
            }
            active = false;
            thread = printer;
            printer = null;
            STACKS.get().clear();
            printLocked("final");
        }
        if (thread != null) {
            thread.interrupt();
        }
        System.out.println(PREFIX + "stopped");
        return status();
    }

    @LuaMethod
    public static String flush() {
        synchronized (LOCK) {
            printLocked("flush");
        }
        return status();
    }

    @LuaMethod
    public static String reset() {
        synchronized (LOCK) {
            STATS.clear();
            windowFrames = 0L;
            windowStartNanos = System.nanoTime();
        }
        return status();
    }

    @LuaMethod
    public static String status() {
        return "active=" + active + " intervalMs=" + intervalMs + " topN=" + topN + " filter=" + filter;
    }

    public static void onPush(LuaClosure closure, JavaFunction javaFunction) {
        if (!active || Thread.currentThread().getId() != ownerThreadId) {
            return;
        }
        try {
            FrameStack stack = STACKS.get();
            boolean parentInScope = stack.size > 0 && stack.labels[stack.size - 1] != null;
            String label = null;
            if (closure != null) {
                if (parentInScope || isBridgeClosure(closure)) {
                    label = luaLabel(closure);
                }
            } else if (javaFunction != null && parentInScope) {
                label = javaLabel(javaFunction);
            }
            long start = label != null ? System.nanoTime() : 0L;
            stack.push(label, start);
            windowFrames++;
        } catch (Throwable ignored) {
        }
    }

    public static void onPop() {
        if (!active || Thread.currentThread().getId() != ownerThreadId) {
            return;
        }
        try {
            FrameStack stack = STACKS.get();
            if (stack.size <= 0) {
                return;
            }
            int index = stack.size - 1;
            stack.size = index;
            String label = stack.labels[index];
            if (label == null) {
                return;
            }
            long elapsed = System.nanoTime() - stack.starts[index];
            if (elapsed < 0L) {
                elapsed = 0L;
            }
            long self = elapsed - stack.children[index];
            if (self < 0L) {
                self = 0L;
            }
            if (index > 0) {
                stack.children[index - 1] += elapsed;
            }
            synchronized (LOCK) {
                Stat stat = STATS.get(label);
                if (stat == null) {
                    stat = new Stat();
                    STATS.put(label, stat);
                }
                stat.calls++;
                stat.totalNanos += elapsed;
                stat.selfNanos += self;
                if (elapsed > stat.maxNanos) {
                    stat.maxNanos = elapsed;
                }
            }
        } catch (Throwable ignored) {
        }
    }

    private static void printerLoop() {
        while (active) {
            long sleep = intervalMs;
            if (sleep < 100L) {
                sleep = 100L;
            }
            try {
                Thread.sleep(sleep);
            } catch (InterruptedException e) {
                return;
            }
            if (!active) {
                return;
            }
            synchronized (LOCK) {
                if (active) {
                    printLocked("live");
                }
            }
        }
    }

    private static void printLocked(String tag) {
        long now = System.nanoTime();
        long windowNanos = Math.max(1L, now - windowStartNanos);
        windowStartNanos = now;
        long frames = windowFrames;
        windowFrames = 0L;
        if (STATS.isEmpty()) {
            return;
        }
        ArrayList<Map.Entry<String, Stat>> entries = new ArrayList<>(STATS.size());
        for (Map.Entry<String, Stat> entry : STATS.entrySet()) {
            entries.add(new java.util.AbstractMap.SimpleImmutableEntry<>(entry.getKey(), entry.getValue().copy()));
        }
        STATS.clear();
        Collections.sort(entries, (a, b) -> Long.compare(b.getValue().selfNanos, a.getValue().selfNanos));
        int count = Math.min(topN, entries.size());
        System.out.println(PREFIX + "top " + count + " tag=" + tag + " window="
                + String.format("%.1f", windowNanos / 1_000_000.0) + "ms frames=" + frames);
        for (int i = 0; i < count; i++) {
            Map.Entry<String, Stat> entry = entries.get(i);
            Stat stat = entry.getValue();
            double selfMs = stat.selfNanos / 1_000_000.0;
            double totalMs = stat.totalNanos / 1_000_000.0;
            double avgMs = stat.calls > 0L ? selfMs / (double) stat.calls : 0.0;
            double maxMs = stat.maxNanos / 1_000_000.0;
            double pct = 100.0 * (double) stat.selfNanos / (double) windowNanos;
            System.out.println(String.format("%s #%d %s self=%.3fms total=%.3fms calls=%d avg=%.4fms max=%.3fms pct=%.1f%%",
                    PREFIX, i + 1, entry.getKey(), selfMs, totalMs, stat.calls, avgMs, maxMs, pct));
        }
    }

    private static boolean isBridgeClosure(LuaClosure closure) {
        String wanted = filter;
        if (wanted == null || wanted.isEmpty() || "*".equals(wanted)) {
            return true;
        }
        String file = luaFile(closure);
        if (file == null || file.isEmpty()) {
            return false;
        }
        return file.toLowerCase().contains(wanted.toLowerCase());
    }

    private static String luaFile(LuaClosure closure) {
        String cached = LUA_FILES.get(closure);
        if (cached != null) {
            return cached;
        }
        String file = null;
        try {
            if (closure.prototype != null && closure.prototype.origin != null) {
                file = closure.prototype.origin.filename();
                if (file == null || file.isEmpty()) {
                    file = closure.prototype.origin.file();
                }
            }
        } catch (Throwable ignored) {
        }
        if (file == null || file.isEmpty()) {
            try {
                file = closure.getSourceName();
            } catch (Throwable ignored) {
            }
        }
        if (file == null) {
            file = "";
        }
        LUA_FILES.put(closure, file);
        return file;
    }

    private static String luaLabel(LuaClosure closure) {
        String cached = LUA_LABELS.get(closure);
        if (cached != null) {
            return cached;
        }
        String file = baseName(luaFile(closure));
        String function = null;
        try {
            function = closure.getFunctionName();
        } catch (Throwable ignored) {
        }
        if (function == null || function.isEmpty()) {
            try {
                function = closure.debugName;
            } catch (Throwable ignored) {
            }
        }
        if (function == null || function.isEmpty()) {
            try {
                if (closure.prototype != null && closure.prototype.name != null) {
                    function = closure.prototype.name;
                }
            } catch (Throwable ignored) {
            }
        }
        if (function == null || function.isEmpty()) {
            function = "?";
        }
        String label = "lua:" + (file.isEmpty() ? "?" : file) + ":" + function;
        LUA_LABELS.put(closure, label);
        return label;
    }

    private static String javaLabel(JavaFunction function) {
        String cached = JAVA_LABELS.get(function);
        if (cached != null) {
            return cached;
        }
        String label = null;
        try {
            if (INVOKER_CLAZZ != null && INVOKER_NAME != null) {
                Object clazzValue = INVOKER_CLAZZ.get(function);
                Object nameValue = INVOKER_NAME.get(function);
                if (clazzValue instanceof Class<?> && nameValue instanceof String) {
                    label = "java:" + ((Class<?>) clazzValue).getSimpleName() + "." + nameValue;
                }
            }
        } catch (Throwable ignored) {
        }
        if (label == null || label.isEmpty()) {
            String text = null;
            try {
                text = String.valueOf(function);
            } catch (Throwable ignored) {
            }
            String className = function.getClass().getSimpleName();
            if (text != null && !text.isEmpty() && text.indexOf('@') < 0) {
                label = "java:" + className + "." + text;
            } else {
                label = "java:" + className;
            }
        }
        JAVA_LABELS.put(function, label);
        return label;
    }

    private static String baseName(String path) {
        if (path == null) {
            return "";
        }
        String normalized = path.replace('\\', '/');
        int slash = normalized.lastIndexOf('/');
        String name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
        if (name.toLowerCase().endsWith(".lua")) {
            name = name.substring(0, name.length() - 4);
        }
        return name;
    }

    private static final class Stat {
        long calls;
        long totalNanos;
        long selfNanos;
        long maxNanos;

        Stat copy() {
            Stat copy = new Stat();
            copy.calls = calls;
            copy.totalNanos = totalNanos;
            copy.selfNanos = selfNanos;
            copy.maxNanos = maxNanos;
            return copy;
        }
    }

    private static final class FrameStack {
        int size;
        String[] labels = new String[64];
        long[] starts = new long[64];
        long[] children = new long[64];

        void push(String label, long start) {
            if (size == labels.length) {
                int capacity = labels.length * 2;
                String[] newLabels = new String[capacity];
                long[] newStarts = new long[capacity];
                long[] newChildren = new long[capacity];
                System.arraycopy(labels, 0, newLabels, 0, labels.length);
                System.arraycopy(starts, 0, newStarts, 0, starts.length);
                System.arraycopy(children, 0, newChildren, 0, children.length);
                labels = newLabels;
                starts = newStarts;
                children = newChildren;
            }
            labels[size] = label;
            starts[size] = start;
            children[size] = 0L;
            size++;
        }

        void clear() {
            for (int i = 0; i < size; i++) {
                labels[i] = null;
                starts[i] = 0L;
                children[i] = 0L;
            }
            size = 0;
        }
    }
}
