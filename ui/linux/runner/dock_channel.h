#ifndef RUNNER_DOCK_CHANNEL_H_
#define RUNNER_DOCK_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// O canal `egeon/dock` (decisão 92): o número no ícone do app, como o
// `dockTile` do macOS. Só a janela principal o registra.
//
//   badge <int>     o número; zero tira
void egeon_dock_channel_attach(FlPluginRegistry* registry);

#endif  // RUNNER_DOCK_CHANNEL_H_
