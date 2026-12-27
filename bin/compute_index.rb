#!/usr/bin/env ruby

require_relative "../core/categories"
require_relative "../statistics/index"

NEW_DAYS = 7
NEW_BADGE = '<span style="background: #1a7f37; color: #fff; border-radius: 1em; padding: 0.15em 0.6em; font-size: 0.75em; font-weight: 600;">New</span>'

# Ids of statistics whose file was first committed within the last NEW_DAYS days, newest first.
# Goes through the whole history, so a file deleted and added again keeps its first date. Renames don't count as additions.
def new_statistic_ids
  git_log = IO.popen(["git", "-C", File.expand_path("..", __dir__), "log", "--diff-filter=A", "--find-renames", "--format=%ct", "--name-only", "--", "statistics"], &:read)
  abort "Could not read the git history to find new statistics." unless $?.success?

  first_committed_at = {}
  committed_at = nil
  git_log.each_line(chomp: true) do |line|
    if line.match?(/\A\d+\z/)
      committed_at = line.to_i
    elsif (statistic_id = line[%r{\Astatistics/([^/]+)\.rb\z}, 1])
      first_committed_at[statistic_id] = [first_committed_at[statistic_id], committed_at].compact.min
    end
  end

  oldest_new = Time.now.to_i - NEW_DAYS * 24 * 60 * 60
  first_committed_at.select { |statistic_id, time| time >= oldest_new }.sort_by { |statistic_id, time| [-time, statistic_id] }.map(&:first)
end

# Generate statistics index.
puts "Computing statistics index."
build_path = File.expand_path("../build", __dir__)

uncategorized = STATISTICS.reject { |statistic_id, statistic_object| CATEGORIES.key?(statistic_object.category) }
unless uncategorized.empty?
  abort "Statistics with a missing or unknown category: #{uncategorized.keys.join(', ')}. Use one of: #{CATEGORIES.keys.join(', ')}."
end

statistics_by_category = STATISTICS.group_by { |statistic_id, statistic_object| statistic_object.category }

# Explicit header ids, so the links don't depend on how Jekyll slugifies "&".
anchor = ->(category) { category.to_s.tr("_", "-") }

# The history may include statistics that no longer exist.
new_ids = new_statistic_ids.select { |statistic_id| STATISTICS.key?(statistic_id) }

contents = CATEGORIES.map { |category, name| "[#{name}](##{anchor[category]}) (#{statistics_by_category.fetch(category, []).size})" }
contents.unshift("[New](#new) (#{new_ids.size})") if new_ids.any?

sections = CATEGORIES.map do |category, name|
  list = statistics_by_category.fetch(category, [])
    .sort_by { |statistics_id, statistic_object| statistic_object.title.gsub(/\d+/) { |number| number.rjust(10, "0") } }
    .map { |statistics_id, statistic_object| "- [#{statistic_object.title}](#{statistics_id})#{" #{NEW_BADGE}" if new_ids.include?(statistics_id)}\n" }
    .join
  "## #{name} {##{anchor[category]}}\n\n#{list}"
end

if new_ids.any?
  list = new_ids.map { |statistic_id| "- [#{STATISTICS[statistic_id].title}](#{statistic_id})\n" }.join
  sections.unshift("## New {#new}\n\n#{list}")
end

destination_path = File.join(build_path, "README.md")
File.write(destination_path, ("All statistics are computed only for competitors from Poland/Polish competitions.\n\n" + contents.join(" · ") + "\n\n" + sections.join("\n") + "\n\n" + "This information is based on competition results owned and maintained by the World Cube Assocation, published at [https://worldcubeassociation.org](https://worldcubeassociation.org) as of #{Time.now.strftime("%B %d, %Y")}."))
puts "Index file generated at #{destination_path}"
