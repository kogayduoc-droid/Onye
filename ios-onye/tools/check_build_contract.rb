#!/usr/bin/env ruby
# Kiểm tra cấu trúc YAML/đường dẫn, KHÔNG biên dịch hoặc xác minh ứng dụng iOS.
require 'yaml'
require 'pathname'
require 'open3'

root = Pathname.new(ARGV[0] || File.expand_path('../..', __dir__)).expand_path
errors = []
def load_yaml(path, errors)
  value = YAML.safe_load(File.read(path))
  raise 'gốc YAML phải là mapping' unless value.is_a?(Hash)
  value
rescue StandardError => e
  errors << "#{path}: #{e.message}"
  {}
end

def lookup(hash, *keys)
  keys.reduce(hash) { |value, key| value.is_a?(Hash) ? value[key] : nil }
end

project = load_yaml(root.join('ios-onye/project.yml'), errors)
errors << 'Tên XcodeGen phải là Onye' unless project['name'] == 'Onye'
errors << 'Target ứng dụng không hợp lệ' unless lookup(project, 'targets', 'Onye', 'type') == 'application'
errors << 'Target XCTest không hợp lệ' unless lookup(project, 'targets', 'OnyeTests', 'type') == 'bundle.unit-test'
%w[Onye OnyeTests].each do |target|
  errors << "#{target} không nhắm iOS" unless lookup(project, 'targets', target, 'platform') == 'iOS'
end
app_sources = lookup(project, 'targets', 'Onye', 'sources')
test_sources = lookup(project, 'targets', 'OnyeTests', 'sources')
errors << 'Thiếu source MochyPort' unless app_sources.is_a?(Array) && app_sources.include?('MochyPort')
errors << 'Thiếu source Tests' unless test_sources.is_a?(Array) && test_sources.include?('Tests')
dependencies = lookup(project, 'targets', 'OnyeTests', 'dependencies')
errors << 'XCTest chưa phụ thuộc app' unless dependencies.is_a?(Array) && dependencies.any? { |entry| entry.is_a?(Hash) && entry['target'] == 'Onye' }
test_targets = lookup(project, 'schemes', 'Onye', 'test', 'targets')
errors << 'Scheme không chạy OnyeTests' unless test_targets.is_a?(Array) && test_targets.include?('OnyeTests')
errors << 'Scheme không build Onye' unless lookup(project, 'schemes', 'Onye', 'build', 'targets', 'Onye') == 'all'
errors << 'Thiếu Info.plist' unless lookup(project, 'targets', 'Onye', 'settings', 'base', 'INFOPLIST_FILE') == 'Info.plist'
errors << 'Thiếu source Swift ứng dụng' if Dir.glob(root.join('ios-onye/MochyPort/*.swift')).empty?
errors << 'Thiếu source XCTest' if Dir.glob(root.join('ios-onye/Tests/*Tests.swift')).empty?

%w[ios-onye.yml ios-onye-device.yml].each do |name|
  workflow = load_yaml(root.join('.github/workflows', name), errors)
  # Psych dùng YAML 1.1 nên khóa "on" có thể được đọc thành true; GitHub dùng tên "on".
  events = workflow['on'] || workflow[true]
  unless events.is_a?(Hash) && events.keys == ['workflow_dispatch']
    errors << "#{name} phải chỉ chạy thủ công"
  end
  jobs = workflow['jobs']
  unless jobs.is_a?(Hash) && jobs.values.any? { |job| job.is_a?(Hash) && job['runs-on'].to_s.start_with?('macos-') }
    errors << "#{name} thiếu job macOS"
  end
  next unless jobs.is_a?(Hash)
  jobs.each do |job_name, job|
    next unless job.is_a?(Hash) && job['steps'].is_a?(Array)
    job['steps'].each_with_index do |step, index|
      next unless step.is_a?(Hash) && step.key?('run')
      script = step['run']
      unless script.is_a?(String)
        errors << "#{name} / #{job_name} / bước #{index + 1}: run không phải chuỗi"
        next
      end
      # Biểu thức GitHub chỉ được thay bằng chữ vô hại để bash -n kiểm tra cú pháp,
      # không chạy lệnh và không giả lập giá trị khi Actions thật chạy.
      shell_text = script.gsub(/\$\{\{.*?\}\}/m, 'GITHUB_EXPRESSION')
      begin
        _, _, status = Open3.capture3('bash', '-n', stdin_data: shell_text)
        errors << "#{name} / #{job_name} / bước #{index + 1}: lỗi cú pháp Bash" unless status.success?
      rescue SystemCallError => e
        errors << "#{name} / #{job_name}: không kiểm tra được Bash (#{e.class})"
      end
    end
  end
end
if errors.empty?
  puts 'Cấu trúc project/workflow và cú pháp Bash cơ bản OK; chưa chạy XcodeGen, build hay XCTest.'
  exit 0
end
errors.each { |message| warn "LỖI: #{message}" }
exit 1
