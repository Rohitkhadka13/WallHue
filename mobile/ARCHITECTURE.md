# Wallhue mobile architecture

The app follows a layered BLoC architecture. Dependencies point in one
direction only:

```
features/  ->  bloc/  ->  repositories/ + services/  ->  network/ + models/
     |            |                                         |
     +------------+------------------ core/ ----------------+
```

## Layers

| Layer | Responsibility | May depend on |
| --- | --- | --- |
| `features/` | Widgets, layout, gestures, navigation, dialogs. Renders state and dispatches events. | `bloc/`, `repositories/`, `services/`, `models/`, `core/` |
| `bloc/` | Business flows and async state. One bloc per feature. Calls repositories/services, never widgets. | `repositories/`, `services/`, `models/`, `core/` |
| `repositories/` | All HTTP API access for a resource. Returns models or typed exceptions. | `network/`, `models/` |
| `services/` | Platform capabilities such as picking a room photo, saving to the gallery, or sharing a file. | `models/`, platform packages |
| `network/` | Dio client, auth token refresh, base-URL discovery and storage. | `models/` |
| `models/` | Plain immutable data objects. No widgets, no Dio. | Dart SDK only |
| `core/` | Theme, palette, image and mask rendering helpers used by more than one layer. | Flutter SDK only |

Feature widgets import repository and service types only to read them from
`RepositoryProvider` and inject them into their route bloc. They never call
those objects directly.

## BLoC rules

1. Every screen is created by a route widget that provides its bloc with
   `BlocProvider`. The route widget reads repositories/services from
   `RepositoryProvider` and injects them into the bloc.
2. Screens use `BlocBuilder` / `BlocConsumer` to render state. They never call
   repositories directly.
3. User intents are events, not direct repository calls. The bloc emits a new
   immutable state for each outcome.
4. One-shot outcomes (snackbar text, “open the editor”) live in state flags.
   The UI consumes them with `BlocListener` and dispatches a `...Handled` event
   so the same message cannot be shown twice.
5. Local `setState` is limited to transient form/gesture state that never
   leaves the widget: text controllers, password visibility, form validation
   mode, an in-progress dialog. Anything that affects data, loading, errors, or
   navigation lives in a bloc.

## Feature map

| Feature | Bloc | Repository/service |
| --- | --- | --- |
| Auth / session | `bloc/auth` | `UserRepository` |
| Home projects | `bloc/projects` | `ProjectRepository`, `PhotoPickerService` |
| Mask editor | `bloc/mask_editor` | `ProjectRepository` |
| Studio preview/render | `bloc/studio` | `ProjectRepository` |
| Result image/save/share | `bloc/result` | `ProjectRepository`, `ResultExportService` |

## Tests

Blocs are tested directly with fake repositories. Screen tests provide the
same fakes through `RepositoryProvider` and verify the rendered state. No test
needs a live backend.
