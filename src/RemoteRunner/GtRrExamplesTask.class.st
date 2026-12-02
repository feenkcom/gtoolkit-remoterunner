Class {
	#name : #GtRrExamplesTask,
	#superclass : #GtRrAbstractExamplesTask,
	#instVars : [
		'ignoreNoTest',
		'retryFailingExamples'
	],
	#category : #'RemoteRunner-Tests'
}

{ #category : #visiting }
GtRrExamplesTask >> acceptVisitor: aVisitor [

	^ aVisitor visitExampleTask: self
]

{ #category : #accessing }
GtRrExamplesTask >> allExamples [
	^ self group examples
]

{ #category : #accessing }
GtRrExamplesTask >> allMethods [
	^ self group examples collect: #method
]

{ #category : #converting }
GtRrExamplesTask >> asExplicitTask [
	"Answer the receiver as a list of explicit examples / tasks"

	| explicitTask |
	explicitTask := GtRrExplicitExampleTask examples: self checkNames.
	explicitTask retryFailingExamples: self retryFailingExamples.
	self retryFailingExamples
		ifTrue: [ explicitTask retryStrategy: self retryStrategy copy ].
	^ explicitTask
]

{ #category : #'as yet unclassified' }
GtRrExamplesTask >> checkNames [

	^ self group examples collect: [ :each | 
		each receiverClass name -> each selector ]
]

{ #category : #accessing }
GtRrExamplesTask >> checkNamesAndTimes [
	| times exampleClassName |
	times := OrderedCollection new.
	self allExamples
		do: [ :example | 
			exampleClassName := example receiverClass name.
			times
				add: {example receiverClass name asString , '>>' , example selector.
						GtRrCheckSchedulingTimes hasUniqueInstance
							ifTrue: [ GtRrCheckSchedulingTimes uniqueInstance
									timeForClassName: exampleClassName
									selector: example selector
									ifAbsent: [ '<none>' ] ]
							ifFalse: [ '<no times>' ].
						example} ].
	^ times sorted: #first descending
]

{ #category : #accessing }
GtRrExamplesTask >> examples [
	^ self group examples
]

{ #category : #'private - running' }
GtRrExamplesTask >> group [

	^ self subclassResponsibility 
]

{ #category : #'private - accessing' }
GtRrExamplesTask >> ignoreNoTest [

	^ ignoreNoTest
]

{ #category : #'private - accessing' }
GtRrExamplesTask >> ignoreNoTest: anObject [

	ignoreNoTest := anObject
]

{ #category : #initialization }
GtRrExamplesTask >> initialize [

	super initialize.
	ignoreNoTest := false.
]

{ #category : #testing }
GtRrExamplesTask >> isExamplesTask [
	"Answer a boolean indicating whether the receiver is for running Gt examples"

	^ true
]

{ #category : #accessing }
GtRrExamplesTask >> retryFailingExamples [
	^ retryFailingExamples ifNil: [ false ]
]

{ #category : #accessing }
GtRrExamplesTask >> retryFailingExamples: aBoolean [
	retryFailingExamples := aBoolean
]

{ #category : #retrying }
GtRrExamplesTask >> retryTaskForExampleNamed: aCheckName [
	| retryTask |
	retryTask := (GtRrExplicitExampleTask examples: {aCheckName})
			constraint: self constraint;
			taskTimeout: self taskTimeout;
			yourself.
	self retryFailingExamples
		ifTrue: [ retryTask
				retryFailingExamples: true;
				ignoreNoTest: self ignoreNoTest;
				retryStrategy: self retryStrategy copy.
			properties ifNotNil: [ retryTask properties: properties copy ] ].
	^ retryTask
]

{ #category : #running }
GtRrExamplesTask >> run [
	| group exampleStartTime exampleEndTime announcement resourceReport exception exampleResult |
	group := self group.
	^ group examples
		collect: [ :exampleWithResult | 
			resourceReport := nil.
			(ignoreNoTest or: [ exampleWithResult ignoreTest not ])
				ifTrue: [ GtRrWorkerCheckStartingSignal new
						example: exampleWithResult example;
						emit.
					resourceReport := GtRrCheckResourcesReport new.
					exampleStartTime := DateAndTime now.
					resourceReport recordSourceReport.
					self allowDebugger
						ifTrue: [ exampleWithResult debug ]
						ifFalse: [ exampleWithResult run ].
					resourceReport recordTargetReport.
					exampleEndTime := DateAndTime now ].
			GtRrWorkerCheckCompletedSignal new
				example: exampleWithResult example;
				emit.

			exampleResult := exampleWithResult result.
			announcement := exampleResult
					ifNil: [ PharoLinkTestCaseSkip new ]
					ifNotNil: [ exampleResult basicReturnValue gtRrResultHolderClass new ].
			announcement
				initializeTestCaseClassName: exampleWithResult receiverClass name
					selector: exampleWithResult selector;
				testCaseStartTimestamp: exampleStartTime;
				testCaseEndTimestamp: exampleEndTime;
				shouldPass: true.
			announcement resourceReport: resourceReport.

			(exampleWithResult isSuccess or: [ exampleResult isNil ])
				ifFalse: [ exception := exampleResult basicReturnValue value.
					announcement
						initializeExceptionClass: exception class
						messageText: ((exception messageText ifNil: [ '' ])
								ifEmpty: [ exception class name ])
						trace: exception stackString
						additionalData: exception pharoLinkAdditionalData ].
			announcement ]
		as: Array
]

{ #category : #initialization }
GtRrExamplesTask >> setIgnoreNoTest [

	ignoreNoTest := true.
]

{ #category : #retrying }
GtRrExamplesTask >> splitFailingExamples [
	| failedResults |
	self retryFailingExamples ifFalse: [ ^ #() ].
	failedResults := self select: [ :each | each isFailure or: [ each isError ] ].
	^ failedResults
		collect: [ :each | self retryTaskForExampleNamed: each checkName ]
]

{ #category : #accessing }
GtRrExamplesTask >> splitTestsIn: aGtRrTaskContext [
	"Split examples into single-check retry tasks. A task-level error retries the whole group. When the task returns results, retry only failed and errored examples if enabled."

	| group |
	self hasErrors ifFalse: [ ^ self splitFailingExamples ].
	group := self group.
	group size = 1 ifTrue: [ ^ {self copy} ].
	^ group
		collect: [ :example | self retryTaskForExampleNamed: example receiverClass name -> example selector ]
]

{ #category : #ui }
GtRrExamplesTask >> summaryAttributes [ 

	^ super summaryAttributes
		add: 'Ignore noTest' -> ignoreNoTest;
		yourself.
]

{ #category : #accessing }
GtRrExamplesTask >> totalCount [
	"Answer the total number of examples the receiver contains"

	^ self group examples size.
]
