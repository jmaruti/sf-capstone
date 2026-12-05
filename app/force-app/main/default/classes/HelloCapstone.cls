public with sharing class HelloCapstone {
    public static String greet(String name) {
        if (String.isBlank(name)) {
            throw new IllegalArgumentException('name is required');
        }
        return 'Hello, ' + name.trim() + '!';
    }
}