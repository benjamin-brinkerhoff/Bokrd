package uy.kohesive.injekt.api;

import java.lang.reflect.ParameterizedType;
import java.lang.reflect.Type;

public abstract class FullTypeReference<T> {
    private final Type type;

    protected FullTypeReference() {
        Type superClass = getClass().getGenericSuperclass();
        if (superClass instanceof ParameterizedType) {
            this.type = ((ParameterizedType) superClass).getActualTypeArguments()[0];
        } else {
            this.type = Object.class;
        }
    }

    public Type getType() {
        return type;
    }
}
