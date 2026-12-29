package se.krka.kahlua.vm;

public class Coroutine {
    public LuaCallFrame pushNewCallFrame(
            LuaClosure closure, JavaFunction javaFunction, int localBase, int returnBase,
            int nArguments, boolean fromLua, boolean insideCoroutine) {
        return null;
    }

    public void popCallFrame() {
    }
}
