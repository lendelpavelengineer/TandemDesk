using System.Drawing;
using System.Windows.Forms;

namespace TandemDesk.UI
{
    // Prompt dialog
    static class PromptDialog
    {
        public static string Ask(string title, string initialText)
        {
            using (Form form = new Form())
            using (TextBox input = new TextBox())
            using (Button accept = new Button())
            using (Button cancel = new Button())
            {
                form.Text = title;
                form.FormBorderStyle = FormBorderStyle.FixedDialog;
                form.StartPosition = FormStartPosition.CenterScreen;
                form.MinimizeBox = false;
                form.MaximizeBox = false;
                form.AutoScaleDimensions = new SizeF(96, 96);
                form.AutoScaleMode = AutoScaleMode.Dpi;
                form.ClientSize = new Size(280, 90);
                input.SetBounds(15, 15, 250, 24);
                input.Text = initialText;
                accept.Text = "OK";
                accept.SetBounds(80, 50, 90, 28);
                accept.DialogResult = DialogResult.OK;
                cancel.Text = "Cancel";
                cancel.SetBounds(175, 50, 90, 28);
                cancel.DialogResult = DialogResult.Cancel;
                form.Controls.Add(input);
                form.Controls.Add(accept);
                form.Controls.Add(cancel);
                form.AcceptButton = accept;
                form.CancelButton = cancel;
                return form.ShowDialog() == DialogResult.OK ? input.Text.Trim() : null;
            }
        }
    }
}
