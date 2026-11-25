import AppKit
import SwiftUI
import ImageIO

extension MetaField {
    var editTag: (String, String, String)? {
        let dc = "http://purl.org/dc/elements/1.1/"
        let ps = "http://ns.adobe.com/photoshop/1.0/"
        switch self {
        case .title: return (dc, "dc", "title")
        case .caption: return (dc, "dc", "description")
        case .keywords: return (dc, "dc", "subject")
        case .creator: return (dc, "dc", "creator")
        case .copyright: return (dc, "dc", "rights")
        case .city: return (ps, "photoshop", "City")
        case .region: return (ps, "photoshop", "State")
        case .country: return (ps, "photoshop", "Country")
        case .credit: return (ps, "photoshop", "Credit")
        case .source: return (ps, "photoshop", "Source")
        case .taken: return (ps, "photoshop", "DateCreated")
        case .aperture: return ("http://ns.adobe.com/exif/1.0/", "exif", "FNumber")
        case .shutter: return ("http://ns.adobe.com/exif/1.0/", "exif", "ExposureTime")
        case .iso: return ("http://ns.adobe.com/exif/1.0/", "exif", "ISOSpeedRatings")
        case .focalLength: return ("http://ns.adobe.com/exif/1.0/", "exif", "FocalLength")
        case .exposureBias: return ("http://ns.adobe.com/exif/1.0/", "exif", "ExposureBiasValue")
        case .camera: return ("http://ns.adobe.com/tiff/1.0/", "tiff", "Model")
        case .lens: return ("http://ns.adobe.com/exif/1.0/aux/", "aux", "Lens")
        case .rating: return ("http://ns.adobe.com/xap/1.0/", "xmp", "Rating")
        case .colorLabel: return ("http://ns.adobe.com/xap/1.0/", "xmp", "Label")
        default: return nil
        }
    }
}

enum MetadataWriter {
    static func failure(_ message: String) -> NSError { NSError(domain: "Metadata", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    static func save(_ item: MediaItem, field: MetaField, value: String, additions: Set<String>? = nil) throws {
        guard let (uri, prefix, name) = field.editTag else { return }
        let fm = FileManager.default
        let destination = item.url.appendingPathExtension("xmp")
        let source = fm.fileExists(atPath: destination.path) ? destination : item.sidecar?.url
        let document: XMLDocument
        if let source {
            let data = try Data(contentsOf: source)
            guard data.count <= 8 * 1024 * 1024,
                  !String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("<!DOCTYPE"),
                  !String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("<!ENTITY") else {
                throw NSError(domain: "XMP", code: 1, userInfo: [NSLocalizedDescriptionKey: "XMP kann nicht sicher bearbeitet werden."])
            }
            document = try XMLDocument(data: data, options: [.nodePreserveAll, .nodeLoadExternalEntitiesNever])
        } else {
            document = try XMLDocument(xmlString: "<x:xmpmeta xmlns:x='adobe:ns:meta/'><rdf:RDF xmlns:rdf='http://www.w3.org/1999/02/22-rdf-syntax-ns#'><rdf:Description rdf:about=''/></rdf:RDF></x:xmpmeta>")
        }
        let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
        let descriptions = try document.nodes(forXPath: "//*[local-name()='Description']").compactMap { $0 as? XMLElement }.filter { $0.uri == rdf }
        guard let description = descriptions.first else { throw NSError(domain: "XMP", code: 2, userInfo: [NSLocalizedDescriptionKey: "XMP enthält keine RDF-Beschreibung."]) }
        var text = value
        if let additions {
            var existing = MetadataReader.read(item)[.keywords] ?? ""
            if let source { existing = XMPDocument.parse(try Data(contentsOf: source)).fields[.keywords] ?? existing }
            text = Set(existing.components(separatedBy: "\n").filter { !$0.isEmpty }).union(additions).sorted().joined(separator: "\n")
        }
        for node in descriptions {
            for child in node.children ?? [] where child.localName == name && child.uri == uri { child.detach() }
            for attr in node.attributes ?? [] where attr.localName == name && attr.uri == uri { attr.detach() }
        }
        // Add a separate description so existing namespace bindings and Nitro data stay intact.
        let target = XMLElement(name: "rdf:Description", uri: rdf)
        target.addNamespace(XMLNode.namespace(withName: prefix, stringValue: uri) as! XMLNode)
        target.addAttribute(XMLNode.attribute(withName: "rdf:about", stringValue: "") as! XMLNode)
        (description.parent as? XMLElement)?.addChild(target)
        let property = XMLElement(name: prefix + ":" + name, uri: uri)
        target.addChild(property)
        if [.keywords, .creator, .title, .caption, .copyright, .iso].contains(field) {
            let alternative = [.title, .caption, .copyright].contains(field)
            let container = XMLElement(name: alternative ? "rdf:Alt" : ((field == .creator || field == .iso) ? "rdf:Seq" : "rdf:Bag"), uri: rdf)
            property.addChild(container)
            let values = field == .keywords ? text.components(separatedBy: "\n").filter { !$0.isEmpty } : [text]
            for value in values {
                let li = XMLElement(name: "rdf:li", uri: rdf); li.stringValue = value
                if alternative { li.addAttribute(XMLNode.attribute(withName: "xml:lang", stringValue: "x-default") as! XMLNode) }
                container.addChild(li)
            }
        } else { property.stringValue = text }
        for node in descriptions where !(node.children ?? []).contains(where: { $0.kind == .element }) && (node.attributes ?? []).allSatisfy({ $0.localName == "about" }) { node.detach() }
        let output = document.xmlData()
        guard CGImageMetadataCreateFromXMPData(output as CFData) != nil else {
            throw NSError(domain: "XMP", code: 3, userInfo: [NSLocalizedDescriptionKey: "Bearbeitetes XMP konnte nicht geprüft werden."])
        }
        if ["jpg", "jpeg"].contains(item.url.pathExtension.lowercased()) {
            guard let imageSource = CGImageSourceCreateWithURL(item.url as CFURL, nil) else { throw failure("JPEG nicht lesbar.") }
            // Only the edited property is merged into the image. Nitro development data stays in its sidecar.
            let packet = try XMLDocument(xmlString: "<x:xmpmeta xmlns:x='adobe:ns:meta/'><rdf:RDF xmlns:rdf='http://www.w3.org/1999/02/22-rdf-syntax-ns#'/></x:xmpmeta>")
            (packet.rootElement()?.children?.first as? XMLElement)?.addChild(target.copy() as! XMLElement)
            guard let metadata = CGImageMetadataCreateFromXMPData(packet.xmlData() as CFData) else { throw failure("JPEG-Metadaten ungültig.") }
            let temporary = item.url.deletingLastPathComponent().appendingPathComponent(".BildAtelier-" + UUID().uuidString + ".jpg")
            defer { try? fm.removeItem(at: temporary) }
            guard let imageDestination = CGImageDestinationCreateWithURL(temporary as CFURL, "public.jpeg" as CFString, 1, nil) else { throw failure("JPEG-Zieldatei konnte nicht angelegt werden.") }
            var imageError: Unmanaged<CFError>?
            guard CGImageDestinationCopyImageSource(imageDestination, imageSource, [kCGImageDestinationMetadata: metadata, kCGImageDestinationMergeMetadata: true] as CFDictionary, &imageError) else {
                throw imageError?.takeRetainedValue() as Error? ?? failure("JPEG-Metadaten konnten nicht gespeichert werden.")
            }
            let previous = fm.fileExists(atPath: destination.path) ? try Data(contentsOf: destination) : nil
            if source != nil { try output.write(to: destination, options: .atomic) }
            do { _ = try fm.replaceItemAt(item.url, withItemAt: temporary) }
            catch {
                if source != nil {
                    if let previous { try previous.write(to: destination, options: .atomic) }
                    else { try fm.removeItem(at: destination) }
                }
                throw error
            }
        } else { try output.write(to: destination, options: .atomic) }
    }
}

struct KeywordGroup: Codable, Identifiable {
    var id = UUID()
    var name: String
    var words: [String] = []
}
final class KeywordLibrary: ObservableObject {
    static let shared = KeywordLibrary()
    @Published var groups: [KeywordGroup] = [] { didSet {
        if let data = try? JSONEncoder().encode(groups) { Preferences.defaults.set(data, forKey: "keywordLibrary") }
    } }
    init() { if let data = Preferences.defaults.data(forKey: "keywordLibrary"), let saved = try? JSONDecoder().decode([KeywordGroup].self, from: data) { groups = saved } }
}

extension AppModel {
    func saveMetadata(_ targets: [MediaItem], field: MetaField, value: String, additions: Set<String>? = nil) {
        guard !isShuttingDown, !fileOperationBusy else { return }
        fileOperationBusy = true
        fileQueue.addOperation { [weak self] in
            var failures: [String] = []
            for item in targets {
                do { try MetadataWriter.save(item, field: field, value: value, additions: additions) }
                catch { failures.append("\(item.url.lastPathComponent): \(error.localizedDescription)") }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.fileOperationBusy = false
                self.refreshFileLocations(targets.map(\.url)); self.refresh(); self.reportFileErrors(failures)
            }
        }
    }
}

struct MetadataLine: View {
    @ObservedObject var model: AppModel
    @ObservedObject var item: MediaItem
    let field: MetaField
    @AtelierState private var showing = false
    @AtelierState private var targets: [MediaItem] = []
    var body: some View {
        Button {
            targets = field == .keywords && model.selectedIDs.contains(item.id) ? model.selectedItems.filter { !$0.isDirectory } : [item]
            showing = true
        } label: {
            Text(item.value(field)).font(.system(size: 11, weight: field == .name ? .medium : .regular))
                .foregroundColor(field == .name ? .primary : .secondary).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(field.editTag == nil || model.fileOperationBusy || !item.metadataLoaded)
            .help("\(field.label): \(item.value(field))" + (field.editTag == nil ? " (schreibgeschützt)" : " – klicken zum Bearbeiten"))
            .popover(isPresented: $showing) {
                MetadataPopover(model: model, targets: targets, field: field, close: { showing = false })
            }
    }
}

struct MetadataPopover: View {
    @ObservedObject var model: AppModel
    let targets: [MediaItem]
    let field: MetaField
    let close: () -> Void
    @ObservedObject private var library = KeywordLibrary.shared
    @AtelierState private var text = ""
    @AtelierState private var chosen: Set<String> = []
    @AtelierState private var initial: Set<String> = []
    @AtelierState private var groupName = ""
    @AtelierState private var newWord = ""
    @AtelierState private var groupID: UUID?
    @AtelierState private var loaded = false
    @AtelierState private var cancelled = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(field.label).font(.headline)
            if field == .keywords {
                Text(targets.count > 1 ? "Zu \(targets.count) Fotos hinzufügen. Vorhandene Stichwörter bleiben erhalten." : "Stichwörter auswählen oder abwählen.").font(.caption)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !initial.isEmpty { DisclosureGroup("Vorhandene Stichwörter") { words(initial.sorted()) } }
                        ForEach(library.groups) { group in
                            DisclosureGroup(group.name) { words(group.words) }
                        }
                        if !chosen.isEmpty { Text("Ausgewählt").font(.caption); words(chosen.sorted()) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 240)
                HStack { TextField("Neue Liste", text: $groupName); Button("Anlegen") {
                    let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }; let group = KeywordGroup(name: name)
                    library.groups.append(group); groupID = group.id; groupName = ""
                } }
                Picker("Liste", selection: $groupID) {
                    Text("Liste wählen").tag(nil as UUID?)
                    ForEach(library.groups) { Text($0.name).tag(Optional($0.id)) }
                }
                HStack { TextField("Neues Stichwort", text: $newWord); Button("Hinzufügen") {
                    let word = newWord.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !word.isEmpty, let index = library.groups.firstIndex(where: { $0.id == groupID }) else { return }
                    if !library.groups[index].words.contains(word) { library.groups[index].words.append(word) }
                    chosen.insert(word); newWord = ""
                }.disabled(groupID == nil) }
            } else {
                TextField(field.label, text: $text).textFieldStyle(.roundedBorder)
                if field == .taken { Text("Datum: JJJJ-MM-TT oder ISO 8601").font(.caption) }
                if field == .rating { Text("Bewertung: -1 bis 5").font(.caption) }
            }
            Text("JPEG/JPG: direkt in der Datei · andere Formate: XMP").font(.caption).foregroundColor(.secondary)
            HStack { Button("Abbrechen") { cancelled = true; close() }; Spacer(); Button("Fertig") { close() }.keyboardShortcut(.defaultAction) }
        }.padding(18).frame(width: 380)
        .onAppear {
            guard !loaded else { return }
            text = targets.first?.metadata[field] ?? ""
            initial = Set(text.components(separatedBy: "\n").filter { !$0.isEmpty })
            chosen = targets.count == 1 ? initial : []
            groupID = library.groups.first?.id; loaded = true
        }
        .onDisappear {
            guard loaded, !cancelled else { return }
            if field == .keywords {
                if targets.count > 1 { if !chosen.isEmpty { model.saveMetadata(targets, field: field, value: "", additions: chosen) } }
                else if chosen != initial { model.saveMetadata(targets, field: field, value: chosen.sorted().joined(separator: "\n")) }
            } else if text != (targets.first?.metadata[field] ?? "") { model.saveMetadata(targets, field: field, value: text) }
        }
    }
    func words(_ values: [String]) -> some View {
        ForEach(values, id: \.self) { word in
            Button { if chosen.contains(word) { chosen.remove(word) } else { chosen.insert(word) } } label: {
                HStack { Text(word); Spacer(); if chosen.contains(word) { Image(systemName: "checkmark") } }
                    .padding(5).background(chosen.contains(word) ? Color.accentColor.opacity(0.25) : Color.clear).cornerRadius(4)
            }.buttonStyle(.plain)
        }
    }
}
