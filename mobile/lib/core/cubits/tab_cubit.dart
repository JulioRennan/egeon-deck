import 'package:flutter_bloc/flutter_bloc.dart';

enum AppTab { home, duos, benches, library, settings }

/// A aba da frente. Vive acima das telas para uma delas poder trocar.
class TabCubit extends Cubit<AppTab> {
  TabCubit() : super(AppTab.home);

  void open(AppTab tab) => emit(tab);
}
