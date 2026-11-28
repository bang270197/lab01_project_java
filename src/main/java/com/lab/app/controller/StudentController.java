package com.lab.app.controller;

import com.lab.app.model.Student;
import com.lab.app.repository.StudentRepository;
import jakarta.validation.Valid;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

@Controller
public class StudentController {

    private final StudentRepository repo;

    public StudentController(StudentRepository repo) {
        this.repo = repo;
    }

    @GetMapping("/")
    public String home() {
        return "redirect:/students";
    }

    // READ - danh sách
    @GetMapping("/students")
    public String list(Model model) {
        model.addAttribute("students", repo.findAll());
        return "students/list";
    }

    // CREATE - form
    @GetMapping("/students/new")
    public String createForm(Model model) {
        model.addAttribute("student", new Student());
        model.addAttribute("title", "Thêm sinh viên");
        return "students/form";
    }

    // UPDATE - form
    @GetMapping("/students/{id}/edit")
    public String editForm(@PathVariable Long id, Model model, RedirectAttributes ra) {
        return repo.findById(id).map(s -> {
            model.addAttribute("student", s);
            model.addAttribute("title", "Sửa sinh viên");
            return "students/form";
        }).orElseGet(() -> {
            ra.addFlashAttribute("error", "Không tìm thấy sinh viên #" + id);
            return "redirect:/students";
        });
    }

    // CREATE / UPDATE - lưu
    @PostMapping("/students")
    public String save(@Valid @ModelAttribute("student") Student student,
                       BindingResult result, Model model, RedirectAttributes ra) {
        if (result.hasErrors()) {
            model.addAttribute("title", student.getId() == null ? "Thêm sinh viên" : "Sửa sinh viên");
            return "students/form";
        }
        repo.save(student);
        ra.addFlashAttribute("message", "Đã lưu sinh viên: " + student.getName());
        return "redirect:/students";
    }

    // DELETE
    @PostMapping("/students/{id}/delete")
    public String delete(@PathVariable Long id, RedirectAttributes ra) {
        repo.deleteById(id);
        ra.addFlashAttribute("message", "Đã xoá sinh viên #" + id);
        return "redirect:/students";
    }
}
