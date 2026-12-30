// GLB 를 돌려 보는 작은 뷰어. three.js 는 vendor/ 에 둔 사본을 쓴다.
import * as THREE from "three";
import { GLTFLoader } from "./vendor/three/examples/jsm/loaders/GLTFLoader.js";
import { OrbitControls } from "./vendor/three/examples/jsm/controls/OrbitControls.js";

/**
 * container 안에 캔버스를 만들고 url 의 GLB 를 보여 준다.
 * 돌려준 dispose() 를 부르면 그리기를 멈추고 자원을 푼다.
 */
export async function mountViewer(container, url) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  container.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  scene.add(new THREE.HemisphereLight(0xffffff, 0x8a8f9c, 1.9));
  const sun = new THREE.DirectionalLight(0xffffff, 2.2);
  sun.position.set(3, 5, 4);
  scene.add(sun);

  const camera = new THREE.PerspectiveCamera(35, 1, 0.01, 1000);
  const controls = new OrbitControls(camera, renderer.domElement);
  controls.enableDamping = true;
  controls.enablePan = false;
  controls.autoRotate = !window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  controls.autoRotateSpeed = 1.6;
  controls.addEventListener("start", () => { controls.autoRotate = false; });

  const gltf = await new GLTFLoader().loadAsync(url);
  const model = gltf.scene;
  let triangles = 0;
  model.traverse((o) => {
    if (!o.isMesh) return;
    const g = o.geometry;
    triangles += (g.index ? g.index.count : g.attributes.position.count) / 3;
  });
  scene.add(model);

  // 모델 크기에 맞춰 카메라와 바닥을 놓는다
  const box = new THREE.Box3().setFromObject(model);
  const size = box.getSize(new THREE.Vector3());
  const center = box.getCenter(new THREE.Vector3());
  const radius = Math.max(size.length() / 2, 0.001);
  const dist = radius / Math.sin((camera.fov * Math.PI) / 360) * 1.08;
  controls.target.copy(center);
  camera.position.copy(center).add(new THREE.Vector3(0.8, 0.5, 1).normalize().multiplyScalar(dist));
  camera.near = dist / 100;
  camera.far = dist * 20;
  controls.minDistance = radius * 0.6;
  controls.maxDistance = dist * 3;

  const grid = new THREE.GridHelper(radius * 4, 16, 0x8a8f9c, 0x8a8f9c);
  grid.position.set(center.x, box.min.y, center.z);
  grid.material.transparent = true;
  grid.material.opacity = 0.28;
  scene.add(grid);

  let alive = true;
  const resize = () => {
    const w = container.clientWidth, h = container.clientHeight;
    if (!w || !h) return;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  };
  const ro = new ResizeObserver(resize);
  ro.observe(container);
  resize();

  const tick = () => {
    if (!alive) return;
    controls.update();
    renderer.render(scene, camera);
    requestAnimationFrame(tick);
  };
  tick();

  return {
    triangles: Math.round(triangles),
    dispose() {
      alive = false;
      ro.disconnect();
      controls.dispose();
      scene.traverse((o) => {
        if (o.geometry) o.geometry.dispose();
        const mats = o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : [];
        for (const m of mats) { if (m.map) m.map.dispose(); m.dispose(); }
      });
      renderer.dispose();
      renderer.forceContextLoss();
      renderer.domElement.remove();
    },
  };
}
