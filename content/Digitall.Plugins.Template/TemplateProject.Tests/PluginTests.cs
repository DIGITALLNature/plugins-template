using System;
using System.Threading.Tasks;
using Digitall.Dataverse.Testing;
using Digitall.Dataverse.Testing.Extensions;
using Microsoft.Xrm.Sdk;

namespace TemplateNamespace.Tests;

public class PluginTests
{
    [Test]
    public async Task Execute_TracesTheTargetAccount()
    {
        var target = new Entity("account") { Id = Guid.NewGuid() };
        var tracing = new RecordingTracingService();
        var services = new PluginExecutionContextBuilder(tracing).WithTarget(target).BuildServiceProvider();

        new Plugin().Execute(services);

        await Assert.That(tracing.Message).Contains($"Plugin triggered for account {target.Id}.");
    }

    private sealed class RecordingTracingService : ITracingService
    {
        public string Message { get; private set; } = "";

        public void Trace(string format, params object[] args)
        {
            Message += string.Format(format, args);
        }
    }
}
