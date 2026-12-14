require 'yaml'
require 'open3'
require 'tmpdir'
require 'fileutils'

repo = File.expand_path('..', __dir__)
action = YAML.load_file(File.join(repo, 'action.yml'))
defaults = action.fetch('inputs').transform_values { |spec| spec.fetch('default', '') }

abort 'FAIL: default source-dir should be resources/icons-src' unless defaults['source-dir'] == 'resources/icons-src'
abort 'FAIL: default output-dir should be src' unless defaults['output-dir'] == 'src'

def run_step(step, context, workspace, temporary, output)
  environment = {
    'GITHUB_WORKSPACE' => workspace,
    'RUNNER_TEMP' => temporary,
    'GITHUB_OUTPUT' => output
  }
  step.fetch('env', {}).each do |key, value|
    environment[key] = value.gsub(/\$\{\{\s*(.*?)\s*\}\}/) { context.fetch(Regexp.last_match(1)) }
  end
  Open3.capture2e(environment, 'bash', '-e', '-o', 'pipefail', '-c', step.fetch('run'))
end

Dir.mktmpdir('air-action-test') do |temporary|
  source = File.join(temporary, 'source images $(false)')
  destination = File.join(temporary, 'generated icons')
  output = File.join(temporary, 'outputs')
  FileUtils.mkdir_p(source)
  FileUtils.cp_r(Dir.glob(File.join(repo, 'example', '*.png')), source)
  FileUtils.rm_f(File.join(source, 'icon-dark.png'))
  assets = File.join(source, '.air-icon-generation-assets-51.5', 'src')
  FileUtils.mkdir_p(assets)
  FileUtils.cp_r(File.join(repo, 'src', 'generate-assets-51.5', '.'), assets)
  legacy_assets = File.join(source, '.air-icon-generation-assets-v2', 'src')
  FileUtils.mkdir_p(legacy_assets)
  FileUtils.cp_r(File.join(repo, 'src', 'generate-assets-legacy', '.'), legacy_assets)
  source_snapshot = Dir.glob(File.join(source, '**', '*'), File::FNM_DOTMATCH).sort

  # Seed existing application files and a stale storyboard file in destination
  FileUtils.mkdir_p(File.join(destination, 'res', 'values'))
  FileUtils.mkdir_p(File.join(destination, 'LaunchScreen.storyboardc'))
  File.write(File.join(destination, 'Main.as'), "package { public class Main {} }\n")
  File.write(File.join(destination, 'res', 'values', 'strings.xml'), "<resources/>\n")
  File.write(File.join(destination, 'LaunchScreen.storyboardc', 'stale.nib'), "stale\n")

  inputs = defaults.merge('source-dir' => source, 'output-dir' => destination)
  context = { 'runner.os' => 'macOS', 'github.action_path' => repo }
  inputs.each { |key, value| context["inputs.#{key}"] = value }
  steps = action.fetch('runs').fetch('steps')

  log, result = run_step(steps.first, context.merge('runner.os' => 'Linux'), repo, temporary, output)
  abort 'FAIL: unsupported runners must fail clearly' if result.success? || !log.include?('requires macOS')

  steps.each do |step|
    log, result = run_step(step, context, repo, temporary, output)
    abort "FAIL: #{step.fetch('name')}\n#{log}" unless result.success?
  end
  expected = "output-dir=#{File.realpath(destination)}"
  abort 'FAIL: normalized output directory' unless File.read(output).strip == expected
  puts 'PASS: action generates validated assets with whitespace and literal shell characters in paths'

  after_snapshot = Dir.glob(File.join(source, '**', '*'), File::FNM_DOTMATCH).sort
  abort "FAIL: source directory was modified:\n#{(after_snapshot - source_snapshot).join("\n")}" unless after_snapshot == source_snapshot
  abort 'FAIL: source directory should not get icon-dark.png' if File.exist?(File.join(source, 'icon-dark.png'))
  abort 'FAIL: source directory should not get tmp dir' if Dir.exist?(File.join(source, '.air-icon-generation-tmp'))
  puts 'PASS: action leaves source-dir clean and keeps intermediates in RUNNER_TEMP'

  abort 'FAIL: unrelated app source file Main.as was removed' unless File.exist?(File.join(destination, 'Main.as'))
  abort 'FAIL: custom Android resource res/values/strings.xml was removed' unless File.exist?(File.join(destination, 'res', 'values', 'strings.xml'))
  abort 'FAIL: stale LaunchScreen.storyboardc file was not cleaned' if File.exist?(File.join(destination, 'LaunchScreen.storyboardc', 'stale.nib'))
  puts 'PASS: action preserves unrelated app files while cleanly replacing LaunchScreen.storyboardc'

  # Verify default resources/icons-src -> src layout in an application workspace
  app_workspace = File.join(temporary, 'app-repo')
  default_source = File.join(app_workspace, 'resources', 'icons-src')
  default_output = File.join(app_workspace, 'src')
  FileUtils.mkdir_p(default_source)
  FileUtils.mkdir_p(default_output)
  FileUtils.cp_r(Dir.glob(File.join(repo, 'example', '*.png')), default_source)
  default_assets = File.join(default_source, '.air-icon-generation-assets-51.5', 'src')
  FileUtils.mkdir_p(default_assets)
  FileUtils.cp_r(File.join(repo, 'src', 'generate-assets-51.5', '.'), default_assets)
  default_context = { 'runner.os' => 'macOS', 'github.action_path' => repo }
  defaults.each { |key, value| default_context["inputs.#{key}"] = value }
  FileUtils.rm_f(output)
  log, result = run_step(steps.last, default_context, app_workspace, temporary, output)
  abort "FAIL: default app layout\n#{log}" unless result.success?
  abort 'FAIL: default output-dir' unless File.read(output).strip == "output-dir=#{File.realpath(default_output)}"
  abort 'FAIL: missing src/Assets.car' unless File.size?(File.join(default_output, 'Assets.car'))
  abort 'FAIL: missing src/icons/icon1024x1024.png' unless File.size?(File.join(default_output, 'icons', 'icon1024x1024.png'))
  puts 'PASS: action defaults work for resources/icons-src -> src layout'

  FileUtils.rm_f(output)
  log, result = run_step(steps.last, context.merge('inputs.asset-version' => 'legacy'), repo, temporary, output)
  abort "FAIL: legacy action input\n#{log}" unless result.success?
  abort 'FAIL: legacy action output' unless File.read(output).strip == expected
  puts 'PASS: action supports legacy assets in the same source directory'

  {
    'invalid asset version' => { 'inputs.asset-version' => 'invalid' },
    'missing source' => { 'inputs.source-dir' => File.join(temporary, 'missing') },
    'overlapping output' => { 'inputs.output-dir' => source },
    'empty output' => { 'inputs.output-dir' => '' },
    'multiline output' => { 'inputs.output-dir' => "#{destination}\nunexpected=value" }
  }.each do |name, overrides|
    FileUtils.rm_f(output)
    log, result = run_step(steps.last, context.merge(overrides), repo, temporary, output)
    abort "FAIL: #{name} should fail\n#{log}" if result.success?
    abort "FAIL: #{name} published output" if File.exist?(output)
    puts "PASS: #{name} rejected"
  end
end
