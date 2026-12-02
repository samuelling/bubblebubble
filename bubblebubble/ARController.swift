import ARKit
import SceneKit
import UIKit
import simd

final class ARController: UIViewController, ARSCNViewDelegate, UIGestureRecognizerDelegate {
    private static let anchorName = "bubblebubble.sheet"

    private let studio: Studio
    private let sceneView = ARSCNView(frame: .zero)
    private let coaching = ARCoachingOverlayView()

    private var sheet: Sheet?
    private var sheetAnchor: ARAnchor?

    private var displayLink: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var probeClock: CFTimeInterval = 0

    private var twist: Float = 0
    private var twistAtGestureStart: Float = 0
    private var zoom: Float = 1
    private var zoomAtGestureStart: Float = 1

    init(studio: Studio) {
        self.studio = studio
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        sceneView.frame = view.bounds
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.delegate = self
        sceneView.scene = SCNScene()
        sceneView.automaticallyUpdatesLighting = false
        sceneView.antialiasingMode = .multisampling4X
        view.addSubview(sceneView)

        coaching.session = sceneView.session
        coaching.goal = .anyPlane
        coaching.activatesAutomatically = true
        coaching.isUserInteractionEnabled = false
        coaching.frame = view.bounds
        coaching.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(coaching)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        sceneView.addGestureRecognizer(tap)

        let rotation = UIRotationGestureRecognizer(target: self, action: #selector(handleRotation(_:)))
        rotation.delegate = self
        sceneView.addGestureRecognizer(rotation)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        sceneView.addGestureRecognizer(pinch)

        studio.startOver = { [weak self] in
            self?.startOver()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        sceneView.session.run(configuration)

        UIApplication.shared.isIdleTimerDisabled = true

        lastTime = 0
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        displayLink?.invalidate()
        displayLink = nil
        sceneView.session.pause()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    // MARK: Frame loop

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastTime == 0 ? 0 : min(now - lastTime, 0.1)
        lastTime = now

        switch studio.phase {
        case .finding:
            probeClock += dt
            if probeClock > 0.4 {
                probeClock = 0
                let center = CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
                if raycast(at: center) != nil {
                    studio.phase = .ready
                }
            }
        case .ready:
            break
        case .drawing:
            guard let sheet = sheet else { return }
            if sheet.chalk != studio.chalk {
                sheet.setChalk(studio.chalk)
            }
            if !studio.paused && !sheet.finished {
                sheet.advance(by: Float(dt) * studio.paceMultiplier)
                if sheet.count != studio.count {
                    studio.count = sheet.count
                }
                if sheet.finished {
                    studio.finished = true
                }
            }
        }
    }

    // MARK: Finding the surface

    private func raycast(at point: CGPoint) -> ARRaycastResult? {
        // With LiDAR the estimated plane follows the real object (a book lying on a table);
        // without it, detected planes are steadier than estimates.
        let hasLidar = ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        let targets: [ARRaycastQuery.Target] = hasLidar
            ? [.estimatedPlane, .existingPlaneGeometry, .existingPlaneInfinite]
            : [.existingPlaneGeometry, .estimatedPlane, .existingPlaneInfinite]
        for target in targets {
            guard let query = sceneView.raycastQuery(from: point, allowing: target, alignment: .any) else {
                continue
            }
            if let result = sceneView.session.raycast(query).first {
                return result
            }
        }
        return nil
    }

    private func xyz(_ v: SIMD4<Float>) -> SIMD3<Float> {
        SIMD3<Float>(v.x, v.y, v.z)
    }

    private func place(at point: CGPoint) {
        guard let hit = raycast(at: point) else {
            flash("No surface there yet. Move the phone a little and tap again.")
            return
        }
        let surface = hit.worldTransform
        let origin = xyz(surface.columns.3)

        // Surface normal, facing the camera.
        var normal = simd_normalize(xyz(surface.columns.1))
        if let camera = sceneView.session.currentFrame?.camera {
            let toCamera = xyz(camera.transform.columns.3) - origin
            if simd_dot(toCamera, normal) < 0 {
                normal = -normal
            }
        }

        // "Right" on the surface is whatever direction looks like screen-right from here,
        // so the corner lines up with how the phone is being held.
        var right = xyz(surface.columns.0)
        if let p = sceneView.unprojectPoint(CGPoint(x: point.x + 80, y: point.y), ontoPlane: surface) {
            let d = p - origin
            if simd_length(d) > 1e-5 {
                right = d
            }
        }
        right = right - normal * simd_dot(right, normal)
        guard simd_length(right) > 1e-6 else {
            flash("Couldn't read that surface. Try tapping again.")
            return
        }
        right = simd_normalize(right)
        let forward = simd_normalize(simd_cross(right, normal))

        // Does the sheet's +z run down the screen or up it?
        var downSign: Float = 1
        if let p = sceneView.unprojectPoint(CGPoint(x: point.x, y: point.y + 80), ontoPlane: surface) {
            downSign = simd_dot(p - origin, forward) >= 0 ? 1 : -1
        }

        // The drawing opens out toward the middle of the view: tap the top-left corner
        // of a book and it spreads right and down, across the cover.
        let spreadsRight = point.x <= sceneView.bounds.midX
        let spreadsDown = point.y <= sceneView.bounds.midY
        let su: Float = spreadsRight ? 1 : -1
        let sv: Float = (spreadsDown ? 1 : -1) * downSign

        var transform = matrix_identity_float4x4
        transform.columns.0 = SIMD4<Float>(right, 0)
        transform.columns.1 = SIMD4<Float>(normal, 0)
        transform.columns.2 = SIMD4<Float>(forward, 0)
        transform.columns.3 = SIMD4<Float>(origin, 1)

        removeSheet()

        let newSheet = Sheet(su: su, sv: sv)
        newSheet.setChalk(studio.chalk)
        sheet = newSheet
        twist = 0
        zoom = 1

        let anchor = ARAnchor(name: ARController.anchorName, transform: transform)
        sheetAnchor = anchor
        sceneView.session.add(anchor: anchor)

        studio.count = 0
        studio.finished = false
        studio.paused = false
        studio.controlsVisible = true
        studio.phase = .drawing
    }

    private func removeSheet() {
        sheet?.root.removeFromParentNode()
        sheet = nil
        if let anchor = sheetAnchor {
            sceneView.session.remove(anchor: anchor)
        }
        sheetAnchor = nil
    }

    private func startOver() {
        removeSheet()
        studio.count = 0
        studio.finished = false
        studio.paused = false
        studio.controlsVisible = true
        studio.phase = .ready
    }

    private func flash(_ text: String) {
        studio.message = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            guard let self = self else { return }
            if self.studio.message == text {
                self.studio.message = nil
            }
        }
    }

    // MARK: Gestures

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: sceneView)
        switch studio.phase {
        case .finding, .ready:
            place(at: point)
        case .drawing:
            studio.controlsVisible.toggle()
        }
    }

    @objc private func handleRotation(_ gesture: UIRotationGestureRecognizer) {
        guard let sheet = sheet else { return }
        if gesture.state == .began {
            twistAtGestureStart = twist
        }
        // Screen rotation is clockwise-positive; rotation about the surface normal is the opposite.
        twist = twistAtGestureStart - Float(gesture.rotation)
        sheet.setTwist(twist)
        sheet.showGuides()
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard let sheet = sheet else { return }
        if gesture.state == .began {
            zoomAtGestureStart = zoom
        }
        zoom = min(max(zoomAtGestureStart * Float(gesture.scale), 0.4), 10)
        sheet.setScale(zoom)
        sheet.showGuides()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    // MARK: ARSCNViewDelegate

    func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
        guard anchor.name == ARController.anchorName else { return }
        let identifier = anchor.identifier
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let sheet = self.sheet,
                  self.sheetAnchor?.identifier == identifier else { return }
            node.addChildNode(sheet.root)
        }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.flash("The camera session stopped: \(error.localizedDescription)")
        }
    }
}
