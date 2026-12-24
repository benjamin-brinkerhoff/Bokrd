package uy.kohesive.injekt.api;

import java.lang.reflect.Type;

public interface InjektFactory {
    Object getInstance(Type forType);
}
