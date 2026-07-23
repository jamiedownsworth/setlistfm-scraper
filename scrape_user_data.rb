require 'json'
require 'nokogiri'
require 'open-uri'
require 'selenium-webdriver'

def get_attended_shows_for_user(username)
  driver = Selenium::WebDriver.for :chrome
  driver.navigate.to "https://www.setlist.fm/attended/#{username}"

  # try to get around cookie consent modal
  begin
    wait = Selenium::WebDriver::Wait.new(timeout: 5)
    consent_btn = wait.until { driver.find_element(css: '#qc-cmp2-container [mode="primary"]') }
    consent_btn.click
  rescue Selenium::WebDriver::Error::TimeoutError
    # modal didn't appear, continue
  end

  setlist_urls = []

  loop do
    doc = Nokogiri::HTML(driver.page_source)

    doc.css('.setlist').each do |setlist|
      link = setlist.css('a').first
      setlist_urls << link.attr('href').sub('..', '')
    end

    next_link = driver.find_elements(css: '.listPagingNavigator a[title="Go to next page"]').first

    break unless next_link

    next_link.click

    sleep 1
  end

  driver.quit

  setlist_urls
end

def parse_setlist(container)
  return [] unless container.at_css('.emptySetlist').nil?

  setlist = []
  song_counter = 0
  set_title = nil

  container.css('.songsList>li').each do |song|
    next if song.classes.include?('setlistFluidAd')

    if song.classes.include?('encore') or song.classes.include?('section')
      set_title = song.text.strip.sub(/:$/, "")
      next
    end

    song_counter += 1 if song.classes.include?('song')

    setlist << {
      title: song.at_css('.songPart').text.strip,
      info: song.at_css('.infoPart').text.strip.gsub(160.chr("UTF-8"), " ").scan(/\(([^)]*)\)/).flatten,
      number: song.classes.include?('song') ? song_counter : nil,
      is_tape: song.classes.include?('tape'),
      set: set_title
    }
  end

  setlist
end

def get_setlist(url)
  doc = Nokogiri::HTML(URI.open("https://www.setlist.fm#{url}"))

  year = doc.at_css('.dateBlock:not(.tiny) .year').text
  month = doc.at_css('.dateBlock:not(.tiny) .month').text
  day = doc.at_css('.dateBlock:not(.tiny) .day').text

  artist = doc.at_css('.setlistHeadline > h1 > strong > a').text
  venue = doc.at_css('.setlistHeadline > h1 > span > a').text

  doors_time = doc.at_css('.rightColumn .times .doors strong')&.text&.gsub(160.chr("UTF-8")," ")
  scheduled_start_time = doc.at_css('.rightColumn .times .scheduled strong')&.text&.gsub(160.chr("UTF-8")," ")
  actual_start_time = doc.at_css('.rightColumn .times .start.showTime strong')&.text&.gsub(160.chr("UTF-8")," ")
  end_time = doc.at_css('.rightColumn .times .end strong')&.text&.gsub(160.chr("UTF-8")," ")

  {
    :date => "#{year}-#{month}-#{day}",
    :artist => artist,
    :venue => venue,

    :doors_time => doors_time,
    :scheduled_start_time => scheduled_start_time,
    :actual_start_time => actual_start_time,
    :end_time => end_time,

    :setlist => parse_setlist(doc.at_css('.setlistContent')),
  }
end

puts 'Enter username:'
username = gets.chomp

setlists = []
setlist_urls = get_attended_shows_for_user username

setlist_urls.each do |setlist_url|
  puts "Fetching #{setlist_url}..."
  setlists << get_setlist(setlist_url)

  # Every 250 setlists, take a long pause to avoid getting temporarily blocked
  sleep 30 if setlists.length % 250 == 0
end

File.open("#{username}.json", 'w') { |file| file.write(setlists.to_json) }

puts 'Done!'