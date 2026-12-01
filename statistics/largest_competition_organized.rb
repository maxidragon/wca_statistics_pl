require_relative "abstract/largest_competition_by_role"

class LargestCompetitionOrganized < LargestCompetitionByRole
  def initialize
    super(role: :organizer)
  end
end
