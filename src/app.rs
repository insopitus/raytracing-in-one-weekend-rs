use std::sync::Arc;

use winit::{event::WindowEvent, window::Window};

use crate::renderer::Renderer;

pub struct States {
    window: Arc<Window>,
    renderer: Renderer,
}

pub struct App {
    states: Option<States>,
}

impl App {
    pub fn new() -> Self {
        Self { states: None }
    }
}
impl winit::application::ApplicationHandler<()> for App {
    fn resumed(&mut self, event_loop: &winit::event_loop::ActiveEventLoop) {
        let window_attr = winit::window::Window::default_attributes()
            .with_title("Raytracing in One Weekend, but on the GPU")
            .with_inner_size(winit::dpi::Size::Logical((800, 600).into()));

        let window = event_loop
            .create_window(window_attr)
            .expect("Creating window");
        let window = Arc::new(window);

        // centering the window
        if let Some(monitor) = window.current_monitor() {
            let screen_size = monitor.size();
            let window_size = window.outer_size();

            window.set_outer_position(winit::dpi::PhysicalPosition {
                x: screen_size.width.saturating_sub(window_size.width) as f64 / 2.
                    + monitor.position().x as f64,
                y: screen_size.height.saturating_sub(window_size.height) as f64 / 2.
                    + monitor.position().y as f64,
            });
        }
        let renderer = Renderer::new(window.clone());
        self.states = Some(States {
            window: window.clone(),
            renderer,
        });
        window.request_redraw();
    }
    fn window_event(
        &mut self,
        event_loop: &winit::event_loop::ActiveEventLoop,
        _window_id: winit::window::WindowId,
        event: winit::event::WindowEvent,
    ) {
        if let Some(states) = &mut self.states {
            let window = &states.window;
            let renderer = &mut states.renderer;
            match event {
                WindowEvent::CloseRequested => {
                    event_loop.exit();
                }
                WindowEvent::Resized(size) => {
                    renderer.resize(size);
                    window.request_redraw();
                }
                WindowEvent::RedrawRequested => {
                    renderer.draw();
                }
                _ => {}
            }
        }
    }
}
