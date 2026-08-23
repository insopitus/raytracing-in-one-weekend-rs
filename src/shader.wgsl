const BACKGROUND_COLOR: vec3f = vec3f(1.0);
const PI: f32 = 3.14159265359;

fn hash(x: u32) -> u32 {
    var n = x;
    n ^= n >> 16;
    n *= 0x7feb352du;
    n ^= n >> 15;
    n *= 0x846ca68bu;
    n ^= n >> 16;
    return n;
}
fn rand2(p:vec2u) -> f32 {
    let h = hash(p.x + hash(p.y));
    return f32(h) * (1.0 / 4294967296.0); // [0,1)
}
fn rand_f32(seed: u32) -> f32 {
    return f32(seed) * (1.0 / 4294967296.0); // [0,1)
}
fn random_vec3_on_unit_sphere(seed: u32) -> vec3f {
    let r1 = rand_f32(seed);
    let r2 = rand_f32(hash(seed));
    let theta = 2.0 * PI * r1;
    let phi   = acos(2.0 * r2 - 1.0);
    let sin_phi = sin(phi);
    return vec3f(sin_phi * cos(theta), sin_phi * sin(theta), cos(phi));
}
struct Scene {
    spheres: array<Primitive, 2>,
}

struct HitRecord {
    hit: bool,
    t: f32,
    position: vec3f,
    normal: vec3f,
    color: vec3f,
}
struct SphereGeometry {
    center: vec3f,
    radius: f32,
}
struct BoxGeometry {
    min: vec3f,
    max: vec3f,
}
struct QuadGeometry {
    q: vec3f,
    u: vec3f,
    v: vec3f,
    n: vec3f,
    d: f32,
    w: vec3f,
}
struct CircleGeometry {
    center: vec3f,
    radius: f32,
    normal: vec3f,
}
struct PlaneGeometry {
    point: vec3f,
    normal: vec3f,
}
struct Primitive {
    geometry: SphereGeometry,
    color: vec3f,
}

struct Ray {
    origin: vec3f,
    direction: vec3f,
}

// Per-frame data uploaded by the renderer.
struct Uniforms {
    resolution: vec4f, // xy = framebuffer size in pixels
    sample_count:u32,
}
@group(0) @binding(0) var<uniform> u_scene: Uniforms;
fn ray_intersects_scene(ray: Ray, scene: Scene) -> HitRecord {
    var hit_record = HitRecord();
    var nearest = 99999999.9; // very large number since there is no infinity
    for (var i = 0; i < 2; i++) {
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
fn ray_intersects_sphere(ray: Ray, sphere: Primitive) -> HitRecord {
    let geometry = sphere.geometry;
    let oc = ray.origin - geometry.center;
    let a = dot(ray.direction, ray.direction);
    let half_b = dot(oc, ray.direction);
    let c = dot(oc, oc) - geometry.radius * geometry.radius;
    let discriminant = half_b * half_b - a * c;
    if discriminant >= 0.0 {
        let sqrtd = sqrt(discriminant);
        // find the nearest root that lies in the acceptable range
        let root = (-half_b - sqrtd) / a;
        let t = root;
        if t < 0.001 {
            return HitRecord();
        }
        let p = ray.origin + ray.direction * t;
        let normal = normalize(p - geometry.center);
        return HitRecord(true, t, p, normal, sphere.color);
    } else {
        return HitRecord();
    }
}
// fn ray_intersects_plane(ray:Ray, plane:PlaneGeometry)->HitRecord{
//     let denom = dot(plane.normal, ray.direction);
//     // no hit if the ray is parallel to the plane
//     if abs(denom) < 1e-8 {
//         return HitRecord();
//     }
//     // return None if the hit point t is outside the range
//     let t = dot(plane.point - ray.origin, plane.normal) / denom;

//     let intersection = ray.origin + ray.direction * t;
//     return HitRecord(true,t,intersection,plane.normal);
// }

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

// const COUNT: i32 = 256;
@fragment
fn fs_main(in: VsOut) -> @location(0) vec4f {
    let ndc = vec2f(2.0 * in.uv.x - 1.0, 2.0 * in.uv.y - 1.0);
    let aspect = u_scene.resolution.x / u_scene.resolution.y;
    let pixel_size = vec2f(2.0 / u_scene.resolution.x, 2.0 / u_scene.resolution.y);
    let camera_pos = vec3f(0.0, 0.0, 3.0);

    let sphere = SphereGeometry(vec3f(0.0), 0.5);
    let ground_sphere = SphereGeometry(vec3f(0.0, -1000.0, 0.0), 999.5);
    let scene = Scene(array<Primitive, 2>(Primitive(sphere, vec3f(0.118, 0.549, 0.969)), Primitive(ground_sphere, vec3f(0.7))));
    var final_color = vec3f(0.0, 0.0, 0.0);
    let px = u32(clamp(in.uv.x * u_scene.resolution.x, 0.0, u_scene.resolution.x - 1.0));
    let py = u32(clamp(in.uv.y * u_scene.resolution.y, 0.0, u_scene.resolution.y - 1.0));
    for (var i:u32 = 0; i < u_scene.sample_count; i++) {
        let hash1 = hash(px + hash(py + hash(u32(i))));
        let hash2 = hash(hash1 + 0x9e3779b9);
        let rd1 = rand_f32(hash1)*2.0-1.0;
        let rd2 = rand_f32(hash2)*2.0-1.0;

        // anti-alias
        let jitter = vec2f(rd1, rd2)*pixel_size;
        let dir = normalize(vec3f((vec2f(ndc.x, ndc.y) + jitter*0.5)*vec2f(aspect, 1.0), -3.0));
        var ray = Ray(camera_pos, dir);
        var color = vec3f(0.0, 0.0, 0.0);
        var depth = 0;
        var attenuation = vec3f(1.0, 1.0, 1.0);
        while depth < 8 {
            let hit_record = ray_intersects_scene(ray, scene);
            if !hit_record.hit {
                color += BACKGROUND_COLOR * attenuation;
                break;
            }
            let seed =hash(px + hash(py + hash(u32(i) + hash(u32(depth)))));
            let new_dir = normalize(hit_record.normal + random_vec3_on_unit_sphere(seed));
            ray = Ray(hit_record.position, new_dir);
            attenuation *= hit_record.color*0.95;

            depth++;
        }
        final_color += color;
    }
    final_color /= f32(u_scene.sample_count);

    return vec4f(final_color, 1.0);
}
