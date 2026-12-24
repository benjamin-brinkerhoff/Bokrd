package uy.kohesive.injekt.api;

import java.lang.reflect.Type;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

public class InjektScope implements InjektFactory {
    private final Map<String, Object> singletons = new ConcurrentHashMap<>();

    public void registerSingleton(Class<?> type, Object instance) {
        singletons.put(type.getName(), instance);
    }

    @Override
    public Object getInstance(Type forType) {
        String key = (forType instanceof Class<?>) ? ((Class<?>) forType).getName() : forType.getTypeName();
        Object existing = singletons.get(key);
        if (existing != null) return existing;
        throw new IllegalStateException("No Injekt singleton registered for " + key);
    }
}
