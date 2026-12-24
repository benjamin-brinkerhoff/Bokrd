package uy.kohesive.injekt;

import uy.kohesive.injekt.api.InjektScope;

public final class InjektKt {
    private static final InjektScope SCOPE = new InjektScope();

    private InjektKt() {}

    public static InjektScope getInjekt() {
        return SCOPE;
    }
}
