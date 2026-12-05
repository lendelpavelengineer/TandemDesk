namespace TandemDesk.Control
{
    // Gamepad
    interface IGamepad
    {
        void Submit(byte[] report);
        void Detach();
    }
}
