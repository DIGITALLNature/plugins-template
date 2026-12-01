using System;
using Digitall.Plugins;
using Digitall.Plugins.Extensions;
using Digitall.Plugins.Registration;
using Microsoft.Xrm.Sdk;

namespace TemplateNamespace;

[PluginRegistration(PluginExecutionMode.Synchronous, "Create", PluginExecutionStage.PreOperation, PrimaryEntityName = "account")]
public sealed class Plugin : PluginSkeleton
{
    protected override void ExecuteInternal(IServiceProvider serviceProvider)
    {
        if (serviceProvider == null)
        {
            throw new ArgumentNullException(nameof(serviceProvider));
        }

        var context = serviceProvider.GetExecutionContext();
        var target = context.GetTarget<Entity>();
        serviceProvider.GetTracingService().Trace("Plugin triggered for {0} {1}.", target.LogicalName, target.Id);
    }
}
