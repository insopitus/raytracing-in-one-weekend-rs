const BACKGROUND_COLOR: vec3f = vec3f(.8, 0.8, 1.0);
fn rand(n: f32) -> f32 {
    return fract(sin(n) * 43758.5453123);
}
struct Scene{
    spheres: array<SphereGeometry, 2>,
}

struct HitRecord{
    hit:bool,
    t:f32,
    position:vec3f,
    normal:vec3f,
}
struct SphereGeometry{
    center: vec3f,
    radius: f32,
}
struct BoxGeometry{
    min: vec3f,
    max: vec3f,
}
struct QuadGeometry{
    q:vec3f,
    u: vec3f,
    v: vec3f,
    n: vec3f,
    d:f32,
    w:vec3f,
}
struct CircleGeometry{
    center: vec3f,
    radius: f32,
    normal: vec3f,
}
struct PlaneGeometry{
    point:vec3f,
    normal:vec3f,
}

struct Ray{
    origin: vec3f,
    direction: vec3f,
}

// Per-frame data uploaded by the renderer.
struct Uniforms {
    resolution: vec4f, // xy = framebuffer size in pixels
}
@group(0) @binding(0) var<uniform> u_scene: Uniforms;
fn ray_intersects_scene(ray: Ray, scene: Scene) -> HitRecord {
    var hit_record = HitRecord();
    var nearest = 99999999.9; // very large number since there is no infinity
    for (var i=0;i<2;i++) {
        let sphere = scene.spheres[i];
        let record = ray_intersects_sphere(ray, sphere);
        if record.hit {
            if record.t < nearest {
                hit_record = record;
                nearest = record.t;
            }
        }
    }
    return hit_record;
}
fn ray_intersects_sphere(ray: Ray, sphere: SphereGeometry) -> HitRecord {
    let oc = ray.origin - sphere.center;
    let a = dot(ray.direction, ray.direction);
    let half_b = dot(oc, ray.direction);
    let c = dot(oc, oc) - sphere.radius * sphere.radius;
    let discriminant = half_b * half_b - a * c;
    if discriminant >= 0.0{
        let sqrtd = sqrt(discriminant);
        // find the nearest root that lies in the acceptable range
        let root = (-half_b - sqrtd) / a;
        let t = root;
        if t<0.0 {
            return HitRecord();
        }
        let p = ray.origin + ray.direction * t;
        let normal = normalize(p-sphere.center);
        return HitRecord(true,t,p, normal);
    }else{
        return HitRecord();
    }
}
fn ray_intersects_plane(ray:Ray, plane:PlaneGeometry)->HitRecord{
    let denom = dot(plane.normal, ray.direction);
    // no hit if the ray is parallel to the plane
    if abs(denom) < 1e-8 {
        return HitRecord();
    }
    // return None if the hit point t is outside the range
    let t = dot(plane.point - ray.origin, plane.normal) / denom;

    let intersection = ray.origin + ray.direction * t;
    return HitRecord(true,t,intersection,plane.normal);
}

// Fullscreen triangle: covers the whole framebuffer without any vertex buffer.
struct VsOut {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
}

@vertex
fn vs_main(@builtin(vertex_index) index: u32) -> VsOut {
    let positions = array<vec2f, 3>(
        vec2f(-1.0, -1.0),
        vec2f(3.0, -1.0),
        vec2f(-1.0, 3.0),
    );
    let uvs = array<vec2f, 3>(
        vec2f(0.0, 0.0),
        vec2f(2.0, 0.0),
        vec2f(0.0, 2.0),
    );
    var out: VsOut;
    out.position = vec4f(positions[index], 0.0, 1.0);
    out.uv = uvs[index];
    return out;
}

// Placeholder fragment shader: outputs a gradient so it's obvious the
// pipeline is working. Replace with the raytracing pass later.
@fragment
fn fs_main(in: VsOut) -> @location(0) vec4f {
    // in.uv spans [0, 2] over the framebuffer; convert it to NDC [-1, 1].
    // (Note: @builtin(position) would be in pixel coordinates here, not NDC.)
    let ndc = vec2f(2.0 * in.uv.x - 1.0, 2.0 * in.uv.y - 1.0);
    let aspect = u_scene.resolution.x / u_scene.resolution.y;
    let camera_pos = vec3f(0.0, 0.0, 3.0);
    // Screen plane at z = 0: half-height 1, half-width scaled by aspect.
    let dir = normalize(vec3f(ndc.x * aspect, ndc.y, -3.0));
    let ray = Ray(camera_pos, dir);
    let sphere = SphereGeometry(vec3f(0.0), 0.5);
    let ground_sphere = SphereGeometry(vec3f(0.0, -1000.0, 0.0), 999.5);
    let scene = Scene(array<SphereGeometry, 2>(sphere, ground_sphere));
    let hit_record = ray_intersects_scene(ray, scene);
    let background = vec4f(BACKGROUND_COLOR, 1.0);
    if !hit_record.hit{
        return background;
    }else{
        let n = hit_record.normal;
        return vec4f(n*0.5+0.5, 1.0);

    }

}
