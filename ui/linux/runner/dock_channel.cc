#include "dock_channel.h"

#include <gio/gio.h>

#include <cstring>

#include "window_channel.h"

namespace {

constexpr char kChannelName[] = "egeon/dock";

// O Linux não tem um "dock" único: o número vai pela API LauncherEntry da
// Unity, um sinal no D-Bus da sessão que o dock do Ubuntu, o Dash to Dock, o
// Plasma e o Plank escutam. O sinal fala do `.desktop` do app, e é por ele que
// o dock acha o ícone: sem `.desktop` instalado (o dev), ninguém mostra nada.
// Um dock que sobe depois só vê o número no próximo sinal.
void emit_count(gint64 count) {
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return;
  g_autofree gchar* app_uri = g_strconcat(
      "application://", egeon_application_id(), ".desktop", nullptr);
  GVariantBuilder properties;
  g_variant_builder_init(&properties, G_VARIANT_TYPE("a{sv}"));
  g_variant_builder_add(&properties, "{sv}", "count",
                        g_variant_new_int64(count));
  g_variant_builder_add(&properties, "{sv}", "count-visible",
                        g_variant_new_boolean(count > 0));
  g_dbus_connection_emit_signal(
      bus, nullptr, "/dev/duckcoder/egeondeck/launcher",
      "com.canonical.Unity.LauncherEntry", "Update",
      g_variant_new("(sa{sv})", app_uri, &properties), nullptr);
}

void on_method_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(fl_method_call_get_name(call), "badge") == 0 && args != nullptr &&
      fl_value_get_type(args) == FL_VALUE_TYPE_INT) {
    emit_count(fl_value_get_int(args));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

}  // namespace

void egeon_dock_channel_attach(FlPluginRegistry* registry) {
  g_autoptr(FlPluginRegistrar) registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "EgeonDock");
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(registrar), kChannelName,
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, on_method_call, nullptr,
                                            nullptr);
  // Como o `egeon/window`: o canal vive pendurado na view e cai com ela.
  g_object_set_data_full(G_OBJECT(registry), "egeon-dock-channel", channel,
                         g_object_unref);
}
