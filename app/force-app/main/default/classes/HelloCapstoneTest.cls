@IsTest
private class HelloCapstoneTest {
    
    @IsTest
    static void greetReturnsMessage() {
        Assert.areEqual('Hello, Sasi!', HelloCapstone.greet('  Sasi '));
    }

    @IsTest
    static void greetRejectsBlankName() {
        try {
            HelloCapstone.greet(' ');
            Assert.fail('Expected IllegalArgumentException');
        } catch (IllegalArgumentException e) {
            Assert.areEqual('name is required', e.getMessage());
        }
    }

}