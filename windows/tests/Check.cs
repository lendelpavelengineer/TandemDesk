using System;

namespace TandemDesk.Tests
{
    // Check
    static class Check
    {
        public static int Failures { get; private set; }

        public static void That(string name, bool condition)
        {
            if (!condition) Failures++;
            Console.WriteLine((condition ? "PASS  " : "FAIL  ") + name);
        }
    }
}
