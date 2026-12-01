require_relative "abstract/largest_competition_alone_by_role"

class LargestCompetitionOrganizedAlone < LargestCompetitionAloneByRole
  def initialize
    super(role: :organizer)
  end
end
