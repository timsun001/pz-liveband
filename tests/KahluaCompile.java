import java.io.FileReader;
import java.lang.reflect.Method;
import java.nio.file.Path;

/** Parse Lua with the exact Kahlua compiler bundled by the installed game, without executing it. */
public final class KahluaCompile {
    private KahluaCompile() {}

    public static void main(String[] args) throws Exception {
        if (args.length == 0) {
            throw new IllegalArgumentException("usage: KahluaCompile <script.lua> [...]");
        }
        Class<?> platformClass = Class.forName("se.krka.kahlua.j2se.J2SEPlatform");
        Class<?> tableClass = Class.forName("se.krka.kahlua.vm.KahluaTable");
        Class<?> compilerClass = Class.forName("se.krka.kahlua.luaj.compiler.LuaCompiler");
        Object platform = platformClass.getMethod("getInstance").invoke(null);
        Object environment = platformClass.getMethod("newEnvironment").invoke(platform);
        Method load = compilerClass.getMethod("loadis", java.io.Reader.class, String.class, tableClass);
        for (String value : args) {
            Path script = Path.of(value).toAbsolutePath().normalize();
            try (FileReader reader = new FileReader(script.toFile())) {
                load.invoke(null, reader, script.toString(), environment);
            }
            System.out.println("OK: " + script);
        }
    }
}
