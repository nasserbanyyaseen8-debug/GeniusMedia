import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var vm: LibraryViewModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    private var s: L10n { settings.strings }

    var body: some View {
        NavigationView {
            ZStack {
                VStack(spacing: 12) {
                    header
                    searchBar
                    filterRow
                    sortBar
                    listArea
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            .navigationBarHidden(true)
            .toastOverlay($vm.toast)
            .sheet(item: $vm.activeSheet) { sheet in
                sheetContent(sheet)
                    .environment(\.layoutDirection, settings.layoutDirection)
                    .environment(\.locale, settings.locale)
                    .preferredColorScheme(settings.preferredColorScheme)
            }
            .alert(item: $vm.activeAlert) { alert in
                switch alert {
                case .delete(let item):
                    return Alert(
                        title: Text(s.deleteConfirmTitle),
                        message: Text(s.deleteConfirmMessage(item.name, isFolder: item.isDirectory)),
                        primaryButton: .destructive(Text(s.deleteAction)) {
                            vm.confirmDelete(item)
                        },
                        secondaryButton: .cancel(Text(s.cancel))
                    )
                case .message(let text):
                    return Alert(
                        title: Text(s.errorTitle),
                        message: Text(text),
                        dismissButton: .default(Text(s.ok))
                    )
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        if vm.canGoBack {
            HStack(spacing: 12) {
                Button {
                    vm.goBack()
                } label: {
                    Image(systemName: settings.language == .arabic ? "chevron.right" : "chevron.left")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(.gmAccent)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.gmCard))
                        .overlay(Circle().stroke(Color.gmAccent.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(PressableButtonStyle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(vm.currentTitle)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                        .lineLimit(1)
                    Text(vm.subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.gmTextSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 6)
                Button {
                    Haptics.impact(.light)
                    vm.requestNewFolder()
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.gmAccent)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.gmAccent.opacity(0.13)))
                        .overlay(Circle().stroke(Color.gmAccent.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(PressableButtonStyle())
            }
        } else {
            ScreenHeader(
                title: s.filesTitle,
                subtitle: s.filesSubtitle,
                trailingIcon: "folder.badge.plus",
                trailingAction: { vm.requestNewFolder() }
            )
        }
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.gmTextTertiary)
            TextField(s.searchFilesPlaceholder, text: $vm.searchText)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.gmTextPrimary)
                .accentColor(.gmAccent)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            if !vm.searchText.isEmpty {
                Button {
                    vm.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.gmTextTertiary)
                }
                .buttonStyle(PlainButtonStyle())
            }
            if vm.isReloading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .gmAccent))
                    .scaleEffect(0.7)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.gmCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.gmSeparator, lineWidth: 1)
        )
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FileFilter.allCases) { filter in
                    FilterChip(title: vm.filterTitle(filter), isSelected: vm.filter == filter) {
                        withAnimation(.easeInOut(duration: 0.2)) { vm.filter = filter }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var sortBar: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(FileSortField.allCases) { field in
                    Button {
                        Haptics.selection()
                        vm.sortField = field
                    } label: {
                        HStack {
                            Text(vm.sortTitle(field))
                            if vm.sortField == field { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 11, weight: .bold))
                    Text("\(s.sortTitle): \(vm.sortTitle(vm.sortField))")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundColor(.gmTextSecondary)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule(style: .continuous).fill(Color.gmCard))
                .overlay(Capsule(style: .continuous).stroke(Color.gmSeparator, lineWidth: 1))
            }

            Spacer(minLength: 4)

            Text(countLabel)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.gmTextTertiary)
                .lineLimit(1)

            Button {
                Haptics.selection()
                vm.ascending.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: vm.ascending ? "arrow.up" : "arrow.down")
                        .font(.system(size: 11, weight: .bold))
                    Text(vm.ascending ? s.sortAscending : s.sortDescending)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundColor(.gmAccent)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule(style: .continuous).fill(Color.gmAccent.opacity(0.12)))
            }
            .buttonStyle(PressableButtonStyle())
        }
    }

    private var countLabel: String {
        switch vm.state.content {
        case .loaded(let items): return s.itemsCount(items.count)
        default: return ""
        }
    }

    // MARK: - List

    private var listArea: some View {
        ScrollView(showsIndicators: false) {
            Group {
                switch vm.state.content {
                case .loading:
                    StateView(kind: .loading, title: s.loadingFiles, message: "", actionTitle: nil, action: nil)
                        .padding(.top, 54)
                case .empty:
                    StateView(
                        kind: .empty,
                        title: s.filesEmptyTitle,
                        message: s.filesEmptyMessage,
                        actionTitle: s.newFolder,
                        action: { vm.requestNewFolder() }
                    )
                    .padding(.top, 42)
                case .error(let message):
                    StateView(
                        kind: .error,
                        title: s.errorTitle,
                        message: message,
                        actionTitle: s.retry,
                        action: { vm.reload(showLoading: true) }
                    )
                    .padding(.top, 42)
                case .loaded(let items):
                    if items.isEmpty {
                        StateView(
                            kind: .empty,
                            title: s.noSearchResultsTitle,
                            message: s.noSearchResultsMessage,
                            actionTitle: vm.isSearchActive ? s.cancel : s.all,
                            action: {
                                if vm.isSearchActive { vm.searchText = "" } else { vm.filter = .all }
                            }
                        )
                        .padding(.top, 42)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(items) { item in
                                FileRowView(item: item)
                            }
                        }
                        .padding(.bottom, 130)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: FileSheet) -> some View {
        switch sheet {
        case .textInput(let request):
            TextInputSheet(
                request: request,
                strings: s,
                onCancel: { vm.dismissSheet() },
                onSubmit: { vm.submitTextInput($0) }
            )
        case .preview(let item):
            FilePreviewView(
                item: item,
                fileURL: vm.fileURL(for: item),
                strings: s,
                language: settings.language,
                onClose: { vm.dismissSheet() }
            )
        case .share(let url):
            ShareSheet(items: [url], onComplete: { vm.dismissSheet() })
        case .export(let url):
            DocumentExportSheet(urls: [url], onComplete: { vm.dismissSheet() })
        case .move(let item):
            MoveSheet(
                item: item,
                destinations: vm.moveDestinations,
                currentParentPath: item.parentPath,
                strings: s,
                onCancel: { vm.dismissSheet() },
                onSelect: { vm.move(item, to: $0) }
            )
        }
    }
}

// MARK: - Row

private struct FileRowView: View {
    let item: FileItem
    @EnvironmentObject private var vm: LibraryViewModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    private var s: L10n { settings.strings }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.impact(.light)
                if item.isDirectory {
                    vm.enterFolder(item)
                } else {
                    vm.openPreview(item)
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(tint.opacity(0.14))
                            .frame(width: 46, height: 46)
                        Image(systemName: vm.icon(for: item))
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(tint)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        HStack(spacing: 5) {
                            Text(metaText)
                                .lineLimit(1)
                            if let location = vm.locationText(for: item) {
                                Text("•")
                                Text(location)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.gmTextTertiary)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())

            Menu {
                menuContent
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.gmTextSecondary)
                    .frame(width: 36, height: 44)
                    .background(Circle().fill(Color.gmField))
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.gmCard)
                .shadow(color: colorScheme == .dark ? Color.black.opacity(0.25) : Color(hex: "#6D28D9").opacity(0.07), radius: 12, x: 0, y: 5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(colorScheme == .dark ? 0.14 : 0.9), tint.opacity(colorScheme == .dark ? 0.25 : 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    @ViewBuilder
    private var menuContent: some View {
        if item.isDirectory {
            Button {
                vm.enterFolder(item)
            } label: {
                Label(s.openFile, systemImage: "folder.fill")
            }
        } else {
            Button {
                vm.openPreview(item)
            } label: {
                Label(s.openFile, systemImage: "eye.fill")
            }
            Button {
                vm.openShare(item)
            } label: {
                Label(s.share, systemImage: "square.and.arrow.up")
            }
            Button {
                vm.saveToPhotos(item)
            } label: {
                Label(s.saveToPhotos, systemImage: "photo.fill")
            }
            Button {
                vm.openExport(item)
            } label: {
                Label(s.saveToFiles, systemImage: "folder")
            }
        }

        Divider()

        Button {
            vm.requestRename(item)
        } label: {
            Label(s.renameTitle, systemImage: "pencil")
        }
        Button {
            vm.requestMove(item)
        } label: {
            Label(s.moveAction, systemImage: "arrow.up.and.down")
        }

        Divider()

        Button {
            vm.requestDelete(item)
        } label: {
            Label(s.delete, systemImage: "trash")
        }
    }

    private var tint: Color {
        if item.isDirectory { return .gmAccent }
        switch item.category ?? .other {
        case .video: return .gmAccent
        case .audio: return .gmAccentBlue
        case .image: return .gmSuccess
        case .archive: return .gmWarning
        case .document: return .gmTextSecondary
        case .other: return .gmAccentBlue
        }
    }

    private var metaText: String {
        let size = ByteFormatter.string(bytes: item.size, language: settings.language)
        if item.isDirectory {
            return "\(s.folderLabel) • \(size)"
        }
        return "\(vm.kindLabel(for: item)) • \(size) • \(item.modifiedAt.gmString(language: settings.language))"
    }
}

// MARK: - Text input sheet

private struct TextInputSheet: View {
    let request: TextInputRequest
    let strings: L10n
    let onCancel: () -> Void
    let onSubmit: (String) -> Void

    @State private var text: String
    @Environment(\.colorScheme) private var colorScheme

    init(request: TextInputRequest, strings: L10n, onCancel: @escaping () -> Void, onSubmit: @escaping (String) -> Void) {
        self.request = request
        self.strings = strings
        self.onCancel = onCancel
        self.onSubmit = onSubmit
        _text = State(initialValue: request.initialText)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            GeniusBackground()
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(request.title)
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                    Spacer()
                    Button {
                        onCancel()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.gmTextSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.gmCard))
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text(request.title == strings.newFolder ? strings.folderName : strings.renameTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.gmTextSecondary)
                    TextField(request.placeholder, text: $text)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                        .accentColor(.gmAccent)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 14)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmCard))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.gmAccent.opacity(0.4), lineWidth: 1))
                }

                HStack(spacing: 10) {
                    Button {
                        onCancel()
                    } label: {
                        Text(strings.cancel).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(cornerRadius: 16, height: 50, tint: .gmTextSecondary))

                    Button {
                        guard !trimmed.isEmpty else { return }
                        Haptics.impact(.medium)
                        onSubmit(trimmed)
                    } label: {
                        Text(request.confirmTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GradientButtonStyle(cornerRadius: 16, height: 50))
                    .disabled(trimmed.isEmpty)
                    .opacity(trimmed.isEmpty ? 0.6 : 1)
                }

                Spacer(minLength: 0)
            }
            .padding(22)
            .padding(.top, 10)
        }
    }
}

// MARK: - Move sheet

private struct MoveSheet: View {
    let item: FileItem
    let destinations: [FolderDestination]
    let currentParentPath: String
    let strings: L10n
    let onCancel: () -> Void
    let onSelect: (FolderDestination) -> Void

    var body: some View {
        ZStack {
            GeniusBackground()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(strings.moveTitle)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                        Text(item.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.gmTextSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button {
                        onCancel()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.gmTextSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.gmCard))
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 9) {
                        ForEach(destinations) { destination in
                            destinationRow(destination)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
        }
    }

    private func destinationRow(_ destination: FolderDestination) -> some View {
        let isCurrent = destination.relativePath == currentParentPath
        return Button {
            guard !isCurrent else { return }
            Haptics.impact(.light)
            onSelect(destination)
        } label: {
            HStack(spacing: 10) {
                if destination.depth > 0 && !destination.isRoot {
                    Spacer().frame(width: CGFloat(min(destination.depth, 5)) * 16)
                }
                Image(systemName: destination.isRoot ? "house.fill" : "folder.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(destination.isRoot ? .gmAccentBlue : .gmAccent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill((destination.isRoot ? Color.gmAccentBlue : Color.gmAccent).opacity(0.12)))
                Text(destination.isRoot ? strings.rootFolderName : destination.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.gmSuccess)
                } else {
                    Image(systemName: "arrow.up.and.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.gmTextTertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.gmCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isCurrent ? Color.gmSuccess.opacity(0.35) : Color.gmSeparator, lineWidth: 1)
            )
            .opacity(isCurrent ? 0.6 : 1)
        }
        .buttonStyle(PressableButtonStyle())
    }
}
