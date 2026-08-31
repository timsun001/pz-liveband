import java.io.FileReader;
import java.io.PrintStream;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.nio.file.Path;

public final class KahluaRunner {
    private KahluaRunner() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 1) {
            throw new IllegalArgumentException("usage: KahluaRunner <script.lua>");
        }

        Path script = Path.of(args[0]).toAbsolutePath().normalize();
        // Project Zomboid B42 currently ships Java 25 classes while this Mac's
        // developer JDK is older. Reflection keeps this tiny launcher
        // compilable with the system JDK and executes it with the game's JRE.
        Class<?> platformClass = Class.forName("se.krka.kahlua.j2se.J2SEPlatform");
        Class<?> platformInterface = Class.forName("se.krka.kahlua.vm.Platform");
        Class<?> tableClass = Class.forName("se.krka.kahlua.vm.KahluaTable");
        Class<?> threadClass = Class.forName("se.krka.kahlua.vm.KahluaThread");
        Class<?> compilerClass = Class.forName("se.krka.kahlua.luaj.compiler.LuaCompiler");
        Class<?> javaFunctionClass = Class.forName("se.krka.kahlua.vm.JavaFunction");
        Class<?> callFrameClass = Class.forName("se.krka.kahlua.vm.LuaCallFrame");

        Object platform = platformClass.getMethod("getInstance").invoke(null);
        Object environment = platformClass.getMethod("newEnvironment").invoke(platform);
        Constructor<?> threadConstructor = threadClass.getConstructor(
                PrintStream.class, platformInterface, tableClass);
        Object thread = threadConstructor.newInstance(System.err, platform, environment);
        threadClass.getField("debugOwnerThread").set(thread, Thread.currentThread());
        Method load = compilerClass.getMethod("loadis", java.io.Reader.class, String.class, tableClass);
        Method protectedCall = threadClass.getMethod("pcall", Object.class, Object[].class);
        Method directCall = threadClass.getMethod("call", Object.class, Object[].class);

        Object dofileFunction = Proxy.newProxyInstance(
                KahluaRunner.class.getClassLoader(),
                new Class<?>[] {javaFunctionClass},
                (proxy, method, invocationArgs) -> {
                    if (!"call".equals(method.getName())) {
                        return method.invoke(proxy, invocationArgs);
                    }
                    Object callFrame = invocationArgs[0];
                    String filename = String.valueOf(callFrameClass.getMethod("get", int.class).invoke(callFrame, 0));
                    Path nestedPath = Path.of(filename);
                    if (!nestedPath.isAbsolute()) {
                        nestedPath = script.getParent().getParent().resolve(nestedPath).normalize();
                    }
                    try (FileReader nestedReader = new FileReader(nestedPath.toFile())) {
                        Object nestedClosure = load.invoke(null, nestedReader, nestedPath.toString(), environment);
                        directCall.invoke(thread, nestedClosure, new Object[0]);
                    }
                    return 0;
                });
        tableClass.getMethod("rawset", Object.class, Object.class)
                .invoke(environment, "dofile", dofileFunction);

        try (FileReader reader = new FileReader(script.toFile())) {
            Object closure = load.invoke(null, reader, script.toString(), environment);
            Object[] result = (Object[]) protectedCall.invoke(thread, closure, new Object[0]);
            if (result.length == 0 || !Boolean.TRUE.equals(result[0])) {
                StringBuilder detail = new StringBuilder("Lua failure");
                for (int index = 1; index < result.length; index++) {
                    detail.append(System.lineSeparator()).append(String.valueOf(result[index]));
                }
                throw new RuntimeException(detail.toString());
            }
        }
    }
}
