using System;

namespace TandemDesk.Tests
{
    // Test program
    static class TestProgram
    {
        static int Main(string[] arguments)
        {
            if (arguments.Length == 5 && arguments[0] == "stream")
            {
                IntegrationPeers.StreamAudio(arguments[1], int.Parse(arguments[2]), double.Parse(arguments[3]), int.Parse(arguments[4]));
                return 0;
            }
            if (arguments.Length == 5 && arguments[0] == "control")
            {
                IntegrationPeers.AcceptControl(arguments[1], int.Parse(arguments[2]), arguments[3], double.Parse(arguments[4]));
                return 0;
            }
            AudioTests.Run();
            ControlTests.Run();
            Console.WriteLine(Check.Failures == 0 ? "ALL PASSED" : "FAILED " + Check.Failures);
            return Check.Failures == 0 ? 0 : 1;
        }
    }
}
