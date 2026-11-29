namespace TandemDesk.Control
{
    // Input injector
    interface IInputInjector
    {
        void Move(int x, int y);
        void Button(int button, bool isDown);
        void Wheel(int vertical, int horizontal);
        void Key(int scanCode, bool isExtended, bool isDown);
    }
}
